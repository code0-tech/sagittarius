# frozen_string_literal: true

module Types
  class StorageObjectOriginEnum < Types::BaseEnum
    description 'How a stored file was created'

    value 'USER_UPLOAD', 'Uploaded directly by a user', value: 'user_upload'
    value 'EXECUTION_OUTPUT', 'Produced by a runtime during a flow execution', value: 'execution_output'
  end
end
