# frozen_string_literal: true

module Types
  class StorageObjectStatusEnum < Types::BaseEnum
    description 'The lifecycle status of a stored file'

    value 'PENDING', 'The upload has been reserved but not yet finalized', value: 'pending'
    value 'COMMITTED', 'The upload has been finalized and the bytes are stored', value: 'committed'
  end
end
