use tonic::codegen::StdError;
use tonic::metadata::MetadataValue;
use tonic::transport::{Channel, Endpoint};
use tucana::sagittarius_rails::file_service_client::FileServiceClient;
use tucana::sagittarius_rails::{
    FileDeleteRequest, FileDeleteResponse, FileMoveRequest, FileMoveResponse, FileStatRequest,
    FileStatResponse, FolderCreateRequest, FolderCreateResponse, FolderDeleteRequest,
    FolderDeleteResponse, FolderListRequest, FolderListResponse, FolderMoveRequest,
    FolderMoveResponse, GetFileDownloadUrlRequest, GetFileDownloadUrlResponse,
    GetFileUploadUrlRequest, GetFileUploadUrlResponse,
};

use super::retry::{RetryPolicy, retry};

pub struct SagittariusRailsFileServiceClient {
    inner: FileServiceClient<Channel>,
    retry_policy: RetryPolicy,
}

impl SagittariusRailsFileServiceClient {
    pub async fn connect<D>(
        dst: D,
        retry_policy: RetryPolicy,
    ) -> Result<Self, tonic::transport::Error>
    where
        D: TryInto<Endpoint>,
        D::Error: Into<StdError>,
    {
        let channel = Endpoint::new(dst)?.connect_lazy();
        Ok(Self {
            inner: FileServiceClient::new(channel),
            retry_policy,
        })
    }

    pub async fn get_file_upload_url(
        &mut self,
        request: GetFileUploadUrlRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<GetFileUploadUrlResponse>, tonic::Status> {
        log::debug!(
            "Proxying a file upload url request for project {}.",
            request.project_id
        );
        retry(&self.retry_policy, || {
            let mut inner = self.inner.clone();
            let mut req = tonic::Request::new(request.clone());
            req.metadata_mut()
                .insert("authorization", authorization.clone());
            async move { inner.get_file_upload_url(req).await }
        })
        .await
    }

    pub async fn get_file_download_url(
        &mut self,
        request: GetFileDownloadUrlRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<GetFileDownloadUrlResponse>, tonic::Status> {
        log::debug!(
            "Proxying a file download url request for file {} in project {}.",
            request.id,
            request.project_id
        );
        retry(&self.retry_policy, || {
            let mut inner = self.inner.clone();
            let mut req = tonic::Request::new(request.clone());
            req.metadata_mut()
                .insert("authorization", authorization.clone());
            async move { inner.get_file_download_url(req).await }
        })
        .await
    }

    /// Reads and `mkdir -p` are idempotent, so they are retried like the URL requests.
    pub async fn stat(
        &mut self,
        request: FileStatRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FileStatResponse>, tonic::Status> {
        retry(&self.retry_policy, || {
            let mut inner = self.inner.clone();
            let req = with_authorization(request.clone(), &authorization);
            async move { inner.stat(req).await }
        })
        .await
    }

    pub async fn list_folder(
        &mut self,
        request: FolderListRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FolderListResponse>, tonic::Status> {
        retry(&self.retry_policy, || {
            let mut inner = self.inner.clone();
            let req = with_authorization(request.clone(), &authorization);
            async move { inner.list_folder(req).await }
        })
        .await
    }

    pub async fn create_folder(
        &mut self,
        request: FolderCreateRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FolderCreateResponse>, tonic::Status> {
        retry(&self.retry_policy, || {
            let mut inner = self.inner.clone();
            let req = with_authorization(request.clone(), &authorization);
            async move { inner.create_folder(req).await }
        })
        .await
    }

    /// Moves and deletes are not retried: a timed out attempt may already have been applied, and a
    /// repetition would then report a misleading result (e.g. not found for a deleted file).
    pub async fn move_file(
        &mut self,
        request: FileMoveRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FileMoveResponse>, tonic::Status> {
        self.inner
            .clone()
            .move_file(with_authorization(request, &authorization))
            .await
    }

    pub async fn delete_file(
        &mut self,
        request: FileDeleteRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FileDeleteResponse>, tonic::Status> {
        self.inner
            .clone()
            .delete_file(with_authorization(request, &authorization))
            .await
    }

    pub async fn move_folder(
        &mut self,
        request: FolderMoveRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FolderMoveResponse>, tonic::Status> {
        self.inner
            .clone()
            .move_folder(with_authorization(request, &authorization))
            .await
    }

    pub async fn delete_folder(
        &mut self,
        request: FolderDeleteRequest,
        authorization: MetadataValue<tonic::metadata::Ascii>,
    ) -> Result<tonic::Response<FolderDeleteResponse>, tonic::Status> {
        self.inner
            .clone()
            .delete_folder(with_authorization(request, &authorization))
            .await
    }
}

fn with_authorization<T>(
    message: T,
    authorization: &MetadataValue<tonic::metadata::Ascii>,
) -> tonic::Request<T> {
    let mut request = tonic::Request::new(message);
    request
        .metadata_mut()
        .insert("authorization", authorization.clone());
    request
}
