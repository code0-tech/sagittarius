# frozen_string_literal: true

require 'rails_helper'

RSpec.describe FunctionDefinition do
  subject { create(:function_definition) }

  describe 'validations' do
    it { is_expected.to validate_length_of(:design).is_at_most(200) }
  end

  describe 'associations' do
    it { is_expected.to belong_to(:runtime).inverse_of(:function_definitions) }
    it { is_expected.to belong_to(:runtime_module).inverse_of(:function_definitions) }
    it { is_expected.to belong_to(:runtime_function_definition) }
    it { is_expected.to have_many(:names).class_name('Translation').inverse_of(:owner) }
    it { is_expected.to have_many(:descriptions).class_name('Translation').inverse_of(:owner) }
    it { is_expected.to have_many(:documentations).class_name('Translation').inverse_of(:owner) }
    it { is_expected.to have_many(:deprecation_messages).class_name('Translation').inverse_of(:owner) }
    it { is_expected.to have_many(:aliases).class_name('Translation') }
    it { is_expected.to have_many(:display_messages).class_name('Translation') }
  end

  describe '#to_grpc' do
    let(:function_definition) { create(:function_definition) }

    def add_parameter(name, **attributes)
      create(
        :parameter_definition,
        function_definition: function_definition,
        runtime_parameter_definition: create(
          :runtime_parameter_definition,
          runtime_function_definition: function_definition.runtime_function_definition,
          runtime_name: name,
          **attributes
        )
      )
    end

    it 'orders parameters by position and puts an active one before a removed one' do
      add_parameter('second', position: 1)
      add_parameter('removed', position: 0, removed_at: Time.zone.now)
      add_parameter('first', position: 0)

      names = function_definition.reload.to_grpc.parameter_definitions.map(&:runtime_name)

      expect(names).to eq(%w[first removed second])
    end

    it 'does not query again when preloaded' do
      add_parameter('first', position: 0)
      preloaded = described_class.preload_for_grpc.find(function_definition.id)

      queries = []
      callback = ->(*, payload) { queries << payload[:sql] unless payload[:name] == 'SCHEMA' }
      ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { preloaded.to_grpc }

      expect(queries).to be_empty
    end
  end
end
