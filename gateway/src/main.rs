use std::sync::Arc;
use std::time::Duration;

use code0_flow::flow_telemetry::{self as telemetry, TelemetrySettings};
use tonic::transport::{Channel, Server};
use tucana::sagittarius_gateway::execution_service_server::ExecutionServiceServer;
use tucana::sagittarius_gateway::file_service_server::FileServiceServer;
use tucana::sagittarius_gateway::flow_service_server::FlowServiceServer;
use tucana::sagittarius_gateway::module_service_server::ModuleServiceServer;
use tucana::sagittarius_gateway::runtime_status_service_server::RuntimeStatusServiceServer;
use tucana::sagittarius_gateway::runtime_usage_service_server::RuntimeUsageServiceServer;

use crate::auth::{JwtClient, JwtVerifier};
use crate::client::execution_service_client::SagittariusRailsExecutionServiceClient;
use crate::client::file_service_client::SagittariusRailsFileServiceClient;
use crate::client::flow_service_client::SagittariusRailsFlowServiceClient;
use crate::client::module_service_client::SagittariusRailsModuleServiceClient;
use crate::client::runtime_status_service_client::SagittariusRailsRuntimeStatusServiceClient;
use crate::client::runtime_usage_service_client::SagittariusRailsRuntimeUsageServiceClient;
use crate::client::token_service_client::SagittariusRailsTokenServiceClient;
use crate::config::Config;
use crate::server::execution_service_server::SagittariusExecutionService;
use crate::server::file_service_server::SagittariusFileService;
use crate::server::flow_service_server::SagittariusFlowService;
use crate::server::health_service::GatewayHealthService;
use crate::server::module_service_server::SagittariusModuleService;
use crate::server::runtime_status_service_server::SagittariusRuntimeStatusService;
use crate::server::runtime_usage_service_server::SagittariusRuntimeUsageService;
use crate::server::stream_registry::{Revalidatable, TokenValidator, spawn_token_revalidation};

mod auth;
mod client;
mod config;
mod http;
mod server;
mod version;

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let config = Config::new();
    let telemetry = telemetry::Telemetry::initialize(
        &config.opentelemetry,
        TelemetrySettings {
            environment: &config.environment,
            default_log_level: &config.log_level,
            service_version: crate::version::runtime_version(),
            instrumentation_name: env!("CARGO_PKG_NAME"),
            initialize_metrics: None,
        },
    )
    .unwrap_or_else(|error| panic!("failed to initialize telemetry: {error}"));
    install_panic_logging();

    log::info!("Starting Sagittarius gateway");
    log::debug!("{config}");

    let result = run(config).await;
    if let Err(error) = &result {
        log::error!("Sagittarius gateway failed: {error:?}");
        telemetry::errors::record("gateway", "run", error.as_ref(), "service=gateway");
    }
    telemetry.shutdown();

    result
}

async fn run(config: Config) -> anyhow::Result<()> {
    let url = config.backend.url.clone();
    let channel = Channel::from_shared(url)?;
    let retry_policy = config.backend.retry.clone();

    let rails_execution_client =
        SagittariusRailsExecutionServiceClient::connect(channel.clone(), retry_policy.clone())
            .await?;
    let rails_file_client =
        SagittariusRailsFileServiceClient::connect(channel.clone(), retry_policy.clone()).await?;
    let rails_flow_client =
        SagittariusRailsFlowServiceClient::connect(channel.clone(), retry_policy.clone()).await?;
    let rails_module_client =
        SagittariusRailsModuleServiceClient::connect(channel.clone(), retry_policy.clone()).await?;
    let rails_status_client =
        SagittariusRailsRuntimeStatusServiceClient::connect(channel.clone(), retry_policy.clone())
            .await?;
    let rails_usage_client =
        SagittariusRailsRuntimeUsageServiceClient::connect(channel.clone(), retry_policy.clone())
            .await?;
    let rails_token_client =
        SagittariusRailsTokenServiceClient::connect(channel.clone(), retry_policy).await?;
    let jwt_client = JwtClient::new_hs256(
        config.auth.jwt_secret.as_bytes(),
        config.auth.jwt_ttl_seconds,
    );
    let jwt_verifier = JwtVerifier::new_hs256(config.auth.jwt_secret.as_bytes());

    let address = match format!("{}:{}", config.grpc.host, config.grpc.port).parse() {
        Ok(addr) => addr,
        Err(e) => panic!("Failed to parse address: {:?}", e),
    };

    let rails_execution_server = SagittariusExecutionService::new(
        rails_execution_client,
        rails_token_client.clone(),
        jwt_client.clone(),
        jwt_verifier.clone(),
    );
    let rails_file_server = SagittariusFileService::new(
        rails_file_client,
        rails_token_client.clone(),
        jwt_client.clone(),
    );
    let rails_flow_server = SagittariusFlowService::new(
        rails_flow_client,
        rails_token_client.clone(),
        jwt_client.clone(),
        jwt_verifier.clone(),
    );
    let rails_module_server = SagittariusModuleService::new(
        rails_module_client,
        rails_token_client.clone(),
        jwt_client.clone(),
        jwt_verifier,
    );
    let rails_status_server = SagittariusRuntimeStatusService::new(
        rails_status_client,
        rails_token_client.clone(),
        jwt_client.clone(),
    );
    let rails_usage_server = SagittariusRuntimeUsageService::new(
        rails_usage_client,
        rails_token_client.clone(),
        jwt_client,
    );

    // A single background task disconnects runtime streams once their token is rotated; it sweeps
    // every streaming service's registry on each tick.
    let revalidation_interval =
        Duration::from_secs(config.auth.token_revalidation_interval_seconds);
    let revalidation_registries: Vec<Arc<dyn Revalidatable>> = vec![
        rails_execution_server.stream_registry(),
        rails_flow_server.stream_registry(),
        rails_module_server.stream_registry(),
    ];
    let revalidation_validator: Arc<dyn TokenValidator> = Arc::new(rails_token_client);
    spawn_token_revalidation(
        revalidation_registries,
        revalidation_validator,
        revalidation_interval,
    );

    let mut server_builder = Server::builder()
        .add_service(ExecutionServiceServer::new(rails_execution_server))
        .add_service(FileServiceServer::new(rails_file_server))
        .add_service(FlowServiceServer::new(rails_flow_server))
        .add_service(ModuleServiceServer::new(rails_module_server))
        .add_service(RuntimeStatusServiceServer::new(rails_status_server))
        .add_service(RuntimeUsageServiceServer::new(rails_usage_server));

    if config.grpc.with_health_service {
        server_builder = server_builder.add_service(
            tonic_health::pb::health_server::HealthServer::new(GatewayHealthService),
        );
    }

    log::info!("Sagittarius gateway listening on {}", address);
    let grpc_server = server_builder.serve_with_shutdown(address, shutdown_signal());

    if config.http.enabled {
        let http_address: std::net::SocketAddr =
            format!("{}:{}", config.http.host, config.http.port).parse()?;
        let listener = tokio::net::TcpListener::bind(http_address).await?;
        let http_state = http::FileUploadState::new(config.files.clone(), reqwest::Client::new());
        let http_server = axum::serve(listener, http::router(http_state))
            .with_graceful_shutdown(shutdown_signal());

        log::info!(
            "Sagittarius gateway HTTP (file upload) listening on {}",
            http_address
        );
        tokio::try_join!(
            async move { grpc_server.await.map_err(anyhow::Error::from) },
            async move { http_server.await.map_err(anyhow::Error::from) },
        )?;
    } else {
        grpc_server.await?;
    }
    log::info!("Sagittarius gateway stopped");

    Ok(())
}

/// Resolves once a Ctrl+C (SIGINT) or SIGTERM is received, so the caller can
/// pass it to `serve_with_shutdown` for a graceful stop.
async fn shutdown_signal() {
    #[cfg(unix)]
    let sigterm = async {
        use tokio::signal::unix::{SignalKind, signal};

        let mut term = signal(SignalKind::terminate()).expect("failed to install SIGTERM handler");
        term.recv().await;
    };

    #[cfg(not(unix))]
    let sigterm = std::future::pending::<()>();

    tokio::select! {
        _ = tokio::signal::ctrl_c() => {
            log::info!("Ctrl+C/Exit signal received, shutting down");
        }
        _ = sigterm => {
            log::info!("SIGTERM received, shutting down");
        }
    }
}

fn install_panic_logging() {
    std::panic::set_hook(Box::new(move |panic_info| {
        let message = if let Some(message) = panic_info.payload().downcast_ref::<&str>() {
            *message
        } else if let Some(message) = panic_info.payload().downcast_ref::<String>() {
            message.as_str()
        } else {
            "<non-string panic payload>"
        };

        let location = panic_info
            .location()
            .map(|location| {
                format!(
                    "{}:{}:{}",
                    location.file(),
                    location.line(),
                    location.column()
                )
            })
            .unwrap_or_else(|| "unknown".into());
        telemetry::errors::panic(message, &location);
    }));
}
