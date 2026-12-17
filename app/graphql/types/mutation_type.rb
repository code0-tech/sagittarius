# frozen_string_literal: true

module Types
  class MutationType < Types::BaseObject
    description 'Root Mutation type'

    include Sagittarius::Graphql::MountMutation

    mount_mutation Mutations::ApplicationSettings::Update
    mount_mutation Mutations::Ai::GenerateFlow
    mount_mutation Mutations::Echo
    mount_mutation Mutations::Namespaces::Members::AssignRoles
    mount_mutation Mutations::Namespaces::Members::BulkInvite
    mount_mutation Mutations::Namespaces::Members::Delete
    mount_mutation Mutations::Namespaces::Members::Invite
    mount_mutation Mutations::Namespaces::Projects::AssignRuntimes
    mount_mutation Mutations::Namespaces::Projects::Create
    mount_mutation Mutations::Namespaces::Projects::Delete
    mount_mutation Mutations::Namespaces::Projects::RuntimeAssignments::UpdateModuleConfigurations
    mount_mutation Mutations::Namespaces::Projects::Update
    mount_mutation Mutations::Namespaces::Projects::Flows::Create
    mount_mutation Mutations::Namespaces::Projects::Flows::Delete
    mount_mutation Mutations::Namespaces::Projects::Flows::TriggerExecution
    mount_mutation Mutations::Namespaces::Projects::Flows::Update
    mount_mutation Mutations::Namespaces::Roles::AssignAbilities
    mount_mutation Mutations::Namespaces::Roles::AssignProjects
    mount_mutation Mutations::Namespaces::Roles::Create
    mount_mutation Mutations::Namespaces::Roles::Delete
    mount_mutation Mutations::Namespaces::Roles::Update
    mount_mutation Mutations::Organizations::Create
    mount_mutation Mutations::Organizations::Delete
    mount_mutation Mutations::Organizations::Update
    mount_mutation Mutations::Runtimes::Create
    mount_mutation Mutations::Runtimes::Delete
    mount_mutation Mutations::Runtimes::RotateToken
    mount_mutation Mutations::Runtimes::Update
    mount_mutation Mutations::StorageFolders::Create
    mount_mutation Mutations::StorageFolders::Delete
    mount_mutation Mutations::StorageFolders::Update
    mount_mutation Mutations::StorageObjects::Delete
    mount_mutation Mutations::StorageObjects::Update
    mount_mutation Mutations::Users::Identity::Link
    mount_mutation Mutations::Users::Identity::Login
    mount_mutation Mutations::Users::Identity::Register
    mount_mutation Mutations::Users::Identity::Unlink
    mount_mutation Mutations::Users::Mfa::BackupCodes::Rotate
    mount_mutation Mutations::Users::Mfa::Totp::Disable
    mount_mutation Mutations::Users::Mfa::Totp::GenerateSecret
    mount_mutation Mutations::Users::Mfa::Totp::ValidateSecret
    mount_mutation Mutations::Users::Create
    mount_mutation Mutations::Users::Delete
    mount_mutation Mutations::Users::EmailVerification
    mount_mutation Mutations::Users::Login
    mount_mutation Mutations::Users::Logout
    mount_mutation Mutations::Users::PasswordResetRequest
    mount_mutation Mutations::Users::PasswordReset
    mount_mutation Mutations::Users::Register
    mount_mutation Mutations::Users::Update
    mount_mutation Mutations::Users::UpdateNamespacePins
    mount_mutation Mutations::Users::UpdateProjectPins
  end
end

Types::MutationType.prepend_extensions
