# frozen_string_literal: true

module StorageEntries
  # Turns the validation errors of a file or folder into a service error, giving the naming conflicts of
  # the file tree their own error codes so clients can react to them (e.g. ask for another name).
  module ErrorResponse
    module_function

    def for(record, error_code:, message:)
      return name_taken if record.errors.of_kind?(:name, :taken) || record.errors.of_kind?(:file_name, :taken)

      if record.errors.of_kind?(:parent, :inclusion)
        return ServiceResponse.error(message: 'A folder cannot be moved into itself or one of its subfolders',
                                     error_code: :storage_folder_cycle)
      end

      ServiceResponse.error(message: message, error_code: error_code, details: record.errors)
    end

    def name_taken
      ServiceResponse.error(message: 'A file or folder with this name already exists in the target folder',
                            error_code: :storage_name_taken)
    end
  end
end
