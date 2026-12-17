# frozen_string_literal: true

module StorageObjects
  # Builds and resolves the short-lived signed tokens that authorize a byte transfer. The tokens
  # themselves are minted by StorageObject (`generates_token_for :upload` / `:download`); this module
  # only wraps them with their expiry and the absolute transfer URL.
  #
  # Two purposes exist and a token of one never verifies as the other:
  # - upload:   a single PUT of the raw content into one pending object
  # - download: a GET of the content of one committed object
  module SignedUrl
    Token = Struct.new(:token, :expires_at)

    module_function

    def encode_upload(storage_object)
      Token.new(storage_object.generate_token_for(:upload), StorageObject::UPLOAD_TOKEN_TTL.from_now)
    end

    def encode_download(storage_object)
      Token.new(storage_object.generate_token_for(:download), StorageObject::DOWNLOAD_TOKEN_TTL.from_now)
    end

    # Absolute URL (see Sagittarius::Configuration.file_storage_external_url) accepting a PUT.
    def upload_url(token)
      "#{Sagittarius::Configuration.file_storage_external_url}/storage_objects/upload?#{{ signature: token }.to_query}"
    end

    # Absolute URL (see Sagittarius::Configuration.file_storage_external_url) serving a GET.
    def download_url(token)
      "#{Sagittarius::Configuration.file_storage_external_url}/storage_objects/download?" \
        "#{{ signature: token }.to_query}"
    end

    # Returns the PENDING StorageObject an upload token points at, or nil when the token is missing,
    # tampered with, expired or of the wrong purpose, or the object is gone or no longer pending.
    def decode_upload(token)
      object = decode(:upload, token)
      object if object&.status_pending? && !object.expired?
    end

    # Returns the COMMITTED StorageObject a download token points at, or nil (see decode_upload).
    def decode_download(token)
      object = decode(:download, token)
      object if object&.status_committed? && !object.expired?
    end

    def decode(purpose, token)
      return nil unless token.is_a?(String) && token.present?

      StorageObject.find_by_token_for(purpose, token)
    end
  end
end
