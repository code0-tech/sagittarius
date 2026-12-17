# frozen_string_literal: true

# A project-owned blob reference, scoped exactly like a flow. The runtime's `FILE` value carries this
# object's database id as its handle instead of the file bytes themselves; the bytes live in
# ActiveStorage (local disk / S3 / ...) and are fetched lazily and authorized against the owning project.
# The project's namespace is the quota anchor.
class StorageObject < ApplicationRecord
  include StorageEntryName

  # pending objects whose upload never finalized are reaped after this long.
  PENDING_TTL = 24.hours

  # TTLs of the signed tokens authorizing a single byte transfer (see StorageObjects::SignedUrl).
  UPLOAD_TOKEN_TTL = 15.minutes
  DOWNLOAD_TOKEN_TTL = 5.minutes

  belongs_to :project, class_name: 'NamespaceProject', inverse_of: :storage_objects
  belongs_to :created_by, class_name: 'User', optional: true, inverse_of: :storage_objects
  # nil = the project root. Moving a file only changes this reference; the id (the FILE handle) and the
  # blob stay the same.
  belongs_to :folder, class_name: 'StorageFolder', optional: true, inverse_of: :storage_objects

  has_one_attached :blob

  # Prefixed because an unprefixed `committed` enum would generate `committed!`,
  # which collides with ActiveRecord's transaction callback of the same name.
  enum :status, { pending: 0, committed: 1 }, default: :pending, prefix: :status
  enum :origin, { user_upload: 0, execution_output: 1 }, default: :user_upload, prefix: :origin
  # What happens when the file name is taken by the time the upload commits (see
  # StorageObjects::CompleteUploadService).
  enum :conflict_strategy, { rename: 0, replace: 1, fail: 2 }, default: :rename, prefix: :on_conflict

  storage_entry_name :file_name, folder: :folder_id
  validate :folder_in_same_project
  validates :content_type, presence: true, length: { maximum: 255 }
  validates :byte_size, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  # Files live forever unless the uploader explicitly set `expires_at`.
  scope :expired, -> { where.not(expires_at: nil).where(expires_at: ..Time.current) }
  scope :stale_pending, -> { status_pending.where(created_at: ..PENDING_TTL.ago) }

  # Signed capabilities for a single byte transfer, bound to exactly one object and purpose. The
  # embedded status both scopes the token to the right phase and invalidates it on transition: an
  # upload token stops verifying the moment the upload is completed (status leaves :pending), and a
  # download token only verifies while the object is committed.
  generates_token_for :upload, expires_in: UPLOAD_TOKEN_TTL do
    status
  end

  generates_token_for :download, expires_in: DOWNLOAD_TOKEN_TTL do
    status
  end

  delegate :namespace, to: :project

  # Absolute path within the project, e.g. "/exports/2026/report.pdf".
  def path
    folder.nil? ? "/#{file_name}" : "#{folder.path}/#{file_name}"
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  # `path` can be handed in to avoid the folder lookups (see StorageFolder.path_map).
  def to_grpc(path: self.path)
    Tucana::Shared::FileMetadata.new(
      id: id,
      file_name: file_name,
      content_type: content_type,
      byte_size: byte_size,
      checksum: checksum.to_s,
      expires_at: expires_at && (expires_at.to_r * 1000).to_i,
      path: path
    )
  end

  private

  def folder_in_same_project
    return if folder.nil? || folder.project_id == project_id

    errors.add(:folder, :invalid)
  end
end
