# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'execution output files Query' do
  include GraphqlHelpers

  let(:owner) { create(:user) }
  let(:namespace) { owner.ensure_namespace }
  let(:project) { create(:namespace_project, namespace: namespace) }
  let(:flow) { create(:flow, project: project) }
  let(:result) { create(:execution_result, flow: flow) }
  let(:attributes) do
    { project: project, execution_identifier: result.execution_identifier, origin: :execution_output }
  end
  let!(:output) { create(:storage_object, :committed, **attributes) }

  let(:query) do
    <<~GRAPHQL
      query {
        namespace(id: "#{namespace.to_global_id}") {
          project(id: "#{project.to_global_id}") {
            flow(id: "#{flow.to_global_id}") {
              executionResult(executionIdentifier: "#{result.execution_identifier}") {
                executionIdentifier
                outputFiles { nodes { id } }
              }
            }
          }
        }
      }
    GRAPHQL
  end

  it 'returns only committed output files in this project for the selected run' do
    create(:storage_object, **attributes)
    create(:storage_object, :committed, **attributes, origin: :user_upload)
    create(:storage_object, :committed, **attributes, execution_identifier: 'another-run')
    create(:storage_object, :committed, **attributes, project: create(:namespace_project, namespace: namespace))

    post_graphql query, current_user: owner

    expect(graphql_data_at(:namespace, :project, :flow, :execution_result)).to eq(
      'executionIdentifier' => result.execution_identifier,
      'outputFiles' => { 'nodes' => [{ 'id' => output.to_global_id.to_s }] }
    )
  end

  it 'hides files from users outside the namespace' do
    post_graphql query, current_user: create(:user)

    expect(graphql_data_at(:namespace)).to be_nil
  end
end
