package main

import rego.v1

# Atlantis fails the policy check on any plan that destroys or replaces a resource. An owner
# listed under `policies` in server-atlantis.yaml lifts it with `atlantis approve_policies`.
deny contains msg if {
    some rc in input.resource_changes
    "delete" in rc.change.actions
    msg := sprintf("%s would be %s. Approve only if this PR removes it on purpose.", [rc.address, outcome(rc.change.actions)])
}

outcome(actions) := "replaced (destroyed, then created again)" if "create" in actions

outcome(actions) := "destroyed" if not "create" in actions
