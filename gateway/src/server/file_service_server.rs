#![allow(dead_code)]

use prost::Message;
use std::sync::Arc;
use tokio::sync::Mutex;
use tucana::sagittarius_gateway::file_service_server::FileService;
use tucana::sagittarius_gateway::{
    FileDeleteRequest, FileDeleteResponse, FileMoveRequest, FileMoveResponse, FileStatRequest,
    FileStatResponse, FolderCreateRequest, FolderCreateResponse, FolderDeleteRequest,
    FolderDeleteResponse, FolderListRequest, FolderListResponse, FolderMoveRequest,
    FolderMoveResponse, GetFileDownloadUrlRequest, GetFileDownloadUrlResponse,
    GetFileUploadUrlRequest, GetFileUploadUrlResponse,
};

use crate::auth::{JwtClient, authentication_token};
use crate::client::file_service_client::SagittariusRailsFileServiceClient;
use crate::client::token_service_client::{
    RuntimeVerificationStatus, SagittariusRailsTokenServiceClient,
};

/// Serves the file storage to Aquila (signed transfer URLs and the file tree operations) on behalf
/// of the runtime the Aquila token belongs to. Sagittarius Rails decides whether that runtime may
/// access the files; the gateway only authenticates and relays.
pub struct SagittariusFileService {
    client: Arc<Mutex<SagittariusRailsFileServiceClient>>,
    token_client: SagittariusRailsTokenServiceClient,
    jwt_client: JwtClient,
}

impl SagittariusFileService {
    pub fn new(
        client: SagittariusRailsFileServiceClient,
        token_client: SagittariusRailsTokenServiceClient,
        jwt_client: JwtClient,
    ) -> Self {
        Self {
            client: Arc::new(Mutex::new(client)),
            token_client,
            jwt_client,
        }
    }

    async fn authenticate(
        &self,
        metadata: &tonic::metadata::MetadataMap,
    ) -> Result<tonic::metadata::MetadataValue<tonic::metadata::Ascii>, tonic::Status> {
        let token = authentication_token(metadata)?;
        let runtime_id = match self.token_client.validate_token(token).await {
            RuntimeVerificationStatus::Verified { runtime_id } => runtime_id,
            RuntimeVerificationStatus::Unverified => {
                return Err(tonic::Status::unauthenticated(
                    "invalid Aquila authentication token",
                ));
            }
        };

        self.jwt_client.authorization_for_runtime(runtime_id)
    }
}

/// The gateway and Rails file protos declare identical messages (same fields, numbers and shared
/// types), so a message is relayed by re-encoding it. The tests below guard that equivalence.
fn relay<From: Message, To: Message + Default>(message: From) -> To {
    To::decode(message.encode_to_vec().as_slice())
        .expect("gateway and rails file messages are wire compatible")
}

impl SagittariusFileService {
    /// Authenticates the Aquila token and converts the request into its Rails counterpart.
    async fn relay_request<From: Message, To: Message + Default>(
        &self,
        request: tonic::Request<From>,
    ) -> Result<(To, tonic::metadata::MetadataValue<tonic::metadata::Ascii>), tonic::Status> {
        let authorization = self.authenticate(request.metadata()).await?;
        Ok((relay(request.into_inner()), authorization))
    }
}

#[tonic::async_trait]
impl FileService for SagittariusFileService {
    async fn get_file_upload_url(
        &self,
        request: tonic::Request<GetFileUploadUrlRequest>,
    ) -> Result<tonic::Response<GetFileUploadUrlResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client
                .get_file_upload_url(rails_request, authorization)
                .await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn get_file_download_url(
        &self,
        request: tonic::Request<GetFileDownloadUrlRequest>,
    ) -> Result<tonic::Response<GetFileDownloadUrlResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client
                .get_file_download_url(rails_request, authorization)
                .await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn stat(
        &self,
        request: tonic::Request<FileStatRequest>,
    ) -> Result<tonic::Response<FileStatResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.stat(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn list_folder(
        &self,
        request: tonic::Request<FolderListRequest>,
    ) -> Result<tonic::Response<FolderListResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.list_folder(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn create_folder(
        &self,
        request: tonic::Request<FolderCreateRequest>,
    ) -> Result<tonic::Response<FolderCreateResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.create_folder(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn move_file(
        &self,
        request: tonic::Request<FileMoveRequest>,
    ) -> Result<tonic::Response<FileMoveResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.move_file(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn delete_file(
        &self,
        request: tonic::Request<FileDeleteRequest>,
    ) -> Result<tonic::Response<FileDeleteResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.delete_file(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn move_folder(
        &self,
        request: tonic::Request<FolderMoveRequest>,
    ) -> Result<tonic::Response<FolderMoveResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.move_folder(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }

    async fn delete_folder(
        &self,
        request: tonic::Request<FolderDeleteRequest>,
    ) -> Result<tonic::Response<FolderDeleteResponse>, tonic::Status> {
        let (rails_request, authorization) = self.relay_request(request).await?;
        let response = {
            let mut client = self.client.lock().await;
            client.delete_folder(rails_request, authorization).await
        }?;
        Ok(tonic::Response::new(relay(response.into_inner())))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tucana::sagittarius_rails as rails;
    use tucana::shared::file_conflict;
    use tucana::shared::{FileMetadata, FolderListing, FolderMetadata, ServiceError};

    fn file() -> FileMetadata {
        FileMetadata {
            id: 7,
            file_name: "out.csv".into(),
            content_type: "text/csv".into(),
            byte_size: 12,
            checksum: "sha256:abc".into(),
            expires_at: Some(1_700_000_000_000),
            path: "/exports/out.csv".into(),
        }
    }

    #[test]
    fn relays_the_upload_request_field_for_field() {
        let request = GetFileUploadUrlRequest {
            file_name: "out.csv".into(),
            content_type: "text/csv".into(),
            expires_at: Some(1_700_000_000_000),
            project_id: 3,
            execution_identifier: "exec-1".into(),
            folder_path: "/exports".into(),
            on_conflict: file_conflict::Strategy::Replace as i32,
        };
        let relayed: rails::GetFileUploadUrlRequest = relay(request.clone());

        assert_eq!(relayed.file_name, request.file_name);
        assert_eq!(relayed.content_type, request.content_type);
        assert_eq!(relayed.expires_at, request.expires_at);
        assert_eq!(relayed.project_id, request.project_id);
        assert_eq!(relayed.execution_identifier, request.execution_identifier);
        assert_eq!(relayed.folder_path, request.folder_path);
        assert_eq!(relayed.on_conflict, request.on_conflict);
    }

    #[test]
    fn relays_oneof_targets() {
        let relayed: rails::FileMoveRequest = relay(FileMoveRequest {
            project_id: 3,
            execution_identifier: "exec-1".into(),
            source: Some(
                tucana::sagittarius_gateway::file_move_request::Source::Path("/a.txt".into()),
            ),
            destination_path: "/b/".into(),
            on_conflict: file_conflict::Strategy::Rename as i32,
        });

        assert_eq!(
            relayed.source,
            Some(rails::file_move_request::Source::Path("/a.txt".into()))
        );
        assert_eq!(relayed.destination_path, "/b/");
    }

    #[test]
    fn relays_responses_with_errors_and_listings() {
        let relayed: FolderListResponse = relay(rails::FolderListResponse {
            listing: Some(FolderListing {
                files: vec![file()],
                folders: vec![FolderMetadata {
                    id: 2,
                    name: "exports".into(),
                    path: "/exports".into(),
                }],
                next_cursor: Some("next".into()),
            }),
            error: Some(ServiceError {
                message: "taken".into(),
                details: vec![],
                code: "storage_name_taken".into(),
            }),
        });

        let listing = relayed.listing.unwrap();
        assert_eq!(listing.files, vec![file()]);
        assert_eq!(listing.folders[0].path, "/exports");
        assert_eq!(listing.next_cursor.as_deref(), Some("next"));
        assert_eq!(relayed.error.unwrap().code, "storage_name_taken");
    }

    #[test]
    fn relays_stat_entries() {
        let relayed: FileStatResponse = relay(rails::FileStatResponse {
            entry: Some(rails::file_stat_response::Entry::File(file())),
            error: None,
        });

        assert_eq!(
            relayed.entry,
            Some(tucana::sagittarius_gateway::file_stat_response::Entry::File(file()))
        );
    }
}
