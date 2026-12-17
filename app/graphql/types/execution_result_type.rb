# frozen_string_literal: true

module Types
  class ExecutionResultType < Types::BaseObject
    description 'Represents an execution result'

    authorize :read_flow

    field :error, Types::ExecutionErrorType,
          null: true,
          description: 'Error returned by the execution result'
    field :execution_identifier, String, null: false, description: 'Runtime identifier for this execution'
    field :finished_at, Types::BigIntType,
          null: false,
          description: 'Unix epoch time in microseconds when this execution result finished'
    field :flow, Types::FlowType,
          null: false,
          description: 'Flow executed by this execution result'
    field :input, GraphQL::Types::JSON,
          null: true,
          description: 'Input recorded in the execution result'
    field :node_results, Types::ExecutionNodeResultType.connection_type,
          null: false,
          description: 'Node results produced by this execution result'
    field :output_files, Types::StorageObjectType.connection_type,
          null: false,
          description: 'Committed files produced by this execution in the flow’s project'
    field :started_at, Types::BigIntType,
          null: false,
          description: 'Unix epoch time in microseconds when this execution result started'
    field :success, GraphQL::Types::JSON,
          null: true,
          description: 'Successful value returned by the execution result'

    id_field ExecutionResult
    timestamps

    def output_files
      object.flow.project.storage_objects.status_committed
            .where(origin: :execution_output, execution_identifier: object.execution_identifier)
            .order(:id)
    end

    def node_results
      object.node_results.order(:position)
    end
  end
end
