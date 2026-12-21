# frozen_string_literal: true

class IncreaseRuntimeModuleDocumentationLengthLimit < Code0::ZeroTrack::Database::Migration[1.1]
  def change
    remove_check_constraint :runtime_modules, 'char_length(documentation) <= 200', name: 'check_d169c23c07'

    add_check_constraint :runtime_modules, 'char_length(documentation) <= 2000', name: 'check_d169c23c07'
  end
end
