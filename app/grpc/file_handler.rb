# frozen_string_literal: true

class FileHandler < Tucana::Sagittarius::Rails::FileService::Service
  include Code0::ZeroTrack::Loggable
  include GrpcHandler

  Proto = Tucana::Sagittarius::Rails

  CONFLICT_STRATEGIES = { RENAME: :rename, REPLACE: :replace, FAIL: :fail }.freeze

  # Called by the gateway when Aquila needs a URL to upload a file for an action. Only the signed URL is
  # returned; the bytes never travel over gRPC but via an HTTP PUT to the gateway ingress. The runtime may
  # only upload into projects it is assigned to; a missing project and one the runtime has no access to are
  # reported identically.
  def get_file_upload_url(request, _call)
    expires_at = nil
    if request.has_expires_at?
      expires_at = Time.zone.at(Rational(request.expires_at, 1000))
      unless expires_at.future?
        return Proto::GetFileUploadUrlResponse.new(
          error: service_error('expires_at must be in the future', :expires_at_in_past)
        )
      end
    end

    res = StorageObjects::PrepareUploadService.new(
      runtime_authentication,
      project: NamespaceProject.find_by(id: request.project_id),
      file_name: request.file_name,
      folder_path: request.folder_path,
      content_type: request.content_type,
      expires_at: expires_at,
      execution_identifier: request.execution_identifier,
      conflict_strategy: conflict_strategy(request.on_conflict, default: :rename)
    ).execute
    return error_response(Proto::GetFileUploadUrlResponse, res) if res.error?

    storage_object = res.payload
    signed = StorageObjects::SignedUrl.encode_upload(storage_object)

    Proto::GetFileUploadUrlResponse.new(
      id: storage_object.id,
      url: StorageObjects::SignedUrl.upload_url(signed.token),
      url_expires_at: epoch_ms(signed.expires_at)
    )
  end

  # Called by the gateway when Aquila needs to download a file a FILE value refers to. The runtime may only
  # fetch files of projects it is assigned to; a file that does not exist, belongs to another project or is
  # not accessible to the runtime is reported identically as not found.
  def get_file_download_url(request, _call)
    storage_object = readable_file(project_id: request.project_id, file_id: request.id)
    return file_not_found(Proto::GetFileDownloadUrlResponse) if storage_object.nil? || !storage_object.blob.attached?

    signed = StorageObjects::SignedUrl.encode_download(storage_object)

    Proto::GetFileDownloadUrlResponse.new(
      url: StorageObjects::SignedUrl.download_url(signed.token),
      url_expires_at: epoch_ms(signed.expires_at),
      file: storage_object.to_grpc
    )
  end

  # Metadata of a file (by id or path) or a folder (by path). Nothing at the target is no error.
  def stat(request, _call)
    project = readable_project(request.project_id)
    return project_not_found(Proto::FileStatResponse) if project.nil?

    case request.target
    when :file_id
      file = readable_file(project_id: project.id, file_id: request.file_id)
      Proto::FileStatResponse.new(file: file&.to_grpc)
    when :path
      path = StorageEntries::Path.parse(request.path)
      return invalid_path(Proto::FileStatResponse) if path.nil?

      entry = path.find_entry(project)
      entry = nil if entry.is_a?(StorageObject) && entry.expired?
      Proto::FileStatResponse.new(**stat_entry(entry))
    else
      Proto::FileStatResponse.new(error: service_error('file_id or path is required', :missing_parameter))
    end
  end

  def list_folder(request, _call)
    project = readable_project(request.project_id)
    return project_not_found(Proto::FolderListResponse) if project.nil?

    folder = find_folder(project, request.path)
    return error_response(Proto::FolderListResponse, folder) if folder.is_a?(ServiceResponse)

    res = StorageFolders::ListService.new(
      runtime_authentication,
      project: project,
      folder: folder,
      recursive: request.recursive,
      pattern: request.pattern,
      limit: request.limit,
      cursor: request.has_cursor? ? request.cursor : nil
    ).execute
    return error_response(Proto::FolderListResponse, res) if res.error?

    Proto::FolderListResponse.new(listing: listing(res.payload))
  end

  # `mkdir -p`: creates the folder and all missing parents; an existing folder is returned unchanged.
  def create_folder(request, _call)
    project = readable_project(request.project_id)
    return project_not_found(Proto::FolderCreateResponse) if project.nil?
    return missing_permission(Proto::FolderCreateResponse) unless allowed?(:create_storage_object, project)

    path = StorageEntries::Path.parse(request.path)
    return invalid_path(Proto::FolderCreateResponse) if path.nil? || path.root?

    folder = path.ensure_folder(project, created_by: nil)
    return invalid_path(Proto::FolderCreateResponse) if folder == :file

    Proto::FolderCreateResponse.new(folder: folder.to_grpc)
  end

  def move_file(request, _call)
    file = target_file(request.project_id, request.source, request)
    return error_response(Proto::FileMoveResponse, file) if file.is_a?(ServiceResponse)

    res = StorageObjects::MoveService.new(
      runtime_authentication, file,
      destination_path: request.destination_path,
      conflict_strategy: conflict_strategy(request.on_conflict, default: :fail)
    ).execute
    return error_response(Proto::FileMoveResponse, res) if res.error?

    Proto::FileMoveResponse.new(file: res.payload.to_grpc)
  end

  def delete_file(request, _call)
    file = target_file(request.project_id, request.target, request)
    return error_response(Proto::FileDeleteResponse, file) if file.is_a?(ServiceResponse)

    metadata = file.to_grpc
    res = StorageObjects::DeleteService.new(runtime_authentication, file).execute
    return error_response(Proto::FileDeleteResponse, res) if res.error?

    Proto::FileDeleteResponse.new(file: metadata)
  end

  def move_folder(request, _call)
    folder = target_folder(request.project_id, request.path)
    return error_response(Proto::FolderMoveResponse, folder) if folder.is_a?(ServiceResponse)

    res = StorageFolders::MoveService.new(runtime_authentication, folder,
                                          destination_path: request.destination_path).execute
    return error_response(Proto::FolderMoveResponse, res) if res.error?

    Proto::FolderMoveResponse.new(folder: res.payload.to_grpc)
  end

  def delete_folder(request, _call)
    folder = target_folder(request.project_id, request.path)
    return error_response(Proto::FolderDeleteResponse, folder) if folder.is_a?(ServiceResponse)

    service = StorageFolders::DeleteService.new(runtime_authentication, folder, recursive: request.recursive)
    res = service.execute
    return error_response(Proto::FolderDeleteResponse, res) if res.error?

    Proto::FolderDeleteResponse.new(deleted_files: service.deleted_files, deleted_folders: service.deleted_folders)
  end

  private

  def runtime_authentication
    # A gRPC handler instance serves requests from multiple runtimes.
    runtime = Runtime.find(Code0::ZeroTrack::Context.current[:runtime][:id])
    Sagittarius::Authentication.new(:runtime, runtime)
  end

  def allowed?(ability, subject)
    Ability.allowed?(runtime_authentication, ability, subject)
  end

  # nil for a missing project and for one the runtime may not read, so both look the same.
  def readable_project(project_id)
    project = NamespaceProject.find_by(id: project_id)
    project if allowed?(:read_storage_object, project)
  end

  # A committed, unexpired file of the project the runtime may read, or nil.
  def readable_file(project_id:, file_id:)
    file = StorageObject.status_committed.find_by(id: file_id, project_id: project_id)
    file if file.present? && !file.expired? && allowed?(:read_storage_object, file)
  end

  # The file a `file_id` / `path` oneof points to, or an error response.
  def target_file(project_id, target, request)
    project = readable_project(project_id)
    return ServiceResponse.error(message: 'Project not found', error_code: :project_not_found) if project.nil?

    file = case target
           when :file_id then readable_file(project_id: project.id, file_id: request.file_id)
           when :path
             path = StorageEntries::Path.parse(request.path)
             return invalid_path_service_response if path.nil?

             entry = path.find_entry(project)
             entry if entry.is_a?(StorageObject) && !entry.expired?
           end
    file || ServiceResponse.error(message: 'Storage object not found', error_code: :storage_object_not_found)
  end

  # The folder at a path (not the root), or an error response.
  def target_folder(project_id, raw_path)
    project = readable_project(project_id)
    return ServiceResponse.error(message: 'Project not found', error_code: :project_not_found) if project.nil?

    path = StorageEntries::Path.parse(raw_path)
    return invalid_path_service_response if path.nil?
    if path.root?
      return ServiceResponse.error(message: 'The root folder cannot be changed', error_code: :invalid_storage_path)
    end

    folder = path.find_folder(project)
    folder == :missing ? folder_not_found_service_response : folder
  end

  # The folder at a path (nil = root), or an error response.
  def find_folder(project, raw_path)
    path = StorageEntries::Path.parse(raw_path)
    return invalid_path_service_response if path.nil?

    folder = path.find_folder(project)
    folder == :missing ? folder_not_found_service_response : folder
  end

  def stat_entry(entry)
    case entry
    when StorageObject then { file: entry.to_grpc }
    when StorageFolder then { folder: entry.to_grpc }
    else {}
    end
  end

  def listing(payload)
    paths = payload[:paths]
    file_path = lambda do |file|
      file.folder_id.nil? ? "/#{file.file_name}" : "#{paths.fetch(file.folder_id)}/#{file.file_name}"
    end

    Tucana::Shared::FolderListing.new(
      files: payload[:files].map { |file| file.to_grpc(path: file_path.call(file)) },
      folders: payload[:folders].map { |folder| folder.to_grpc(path: paths.fetch(folder.id)) },
      next_cursor: payload[:next_cursor]
    )
  end

  def conflict_strategy(value, default:)
    CONFLICT_STRATEGIES.fetch(value, default)
  end

  def epoch_ms(time)
    (time.to_r * 1000).to_i
  end

  def service_error(message, code)
    Tucana::Shared::ServiceError.new(message: message, code: code.to_s)
  end

  def error_response(response_class, service_response)
    response_class.new(error: service_error(service_response.message, service_response.payload[:error_code]))
  end

  def project_not_found(response_class)
    response_class.new(error: service_error('Project not found', :project_not_found))
  end

  def file_not_found(response_class)
    response_class.new(error: service_error('Storage object not found', :storage_object_not_found))
  end

  def missing_permission(response_class)
    response_class.new(error: service_error('Missing permissions', :missing_permission))
  end

  def invalid_path(response_class)
    response_class.new(error: service_error('The path is not valid or runs through a file', :invalid_storage_path))
  end

  def invalid_path_service_response
    ServiceResponse.error(message: 'The path is not valid or runs through a file', error_code: :invalid_storage_path)
  end

  def folder_not_found_service_response
    ServiceResponse.error(message: 'Storage folder not found', error_code: :storage_folder_not_found)
  end
end
