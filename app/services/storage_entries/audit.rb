# frozen_string_literal: true

module StorageEntries
  # Audits a change of a project's file tree. Runtimes (actions changing files during an execution) have no
  # user to attribute an event to, which an audit event requires, so only changes by users are audited.
  module Audit
    module_function

    def call(type, current_authentication, **payload)
      user = current_authentication.user
      return if user.nil?

      AuditService.audit(type, author_id: user.id, **payload)
    end
  end
end
