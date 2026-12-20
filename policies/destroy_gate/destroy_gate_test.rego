package main

import rego.v1

plan(actions) := {"resource_changes": [{"address": "google_secret_manager_secret.example", "change": {"actions": actions}}]}

test_destroy_is_denied if {
    msgs := deny with input as plan(["delete"])
    msgs == {"google_secret_manager_secret.example would be destroyed. Approve only if this PR removes it on purpose."}
}

test_replace_is_denied if {
    msgs := deny with input as plan(["delete", "create"])
    count(msgs) == 1
    some msg in msgs
    contains(msg, "replaced")
}

test_create_before_destroy_replace_is_denied if {
    msgs := deny with input as plan(["create", "delete"])
    count(msgs) == 1
}

test_create_passes if {
    count(deny) == 0 with input as plan(["create"])
}

test_update_passes if {
    count(deny) == 0 with input as plan(["update"])
}

test_no_op_passes if {
    count(deny) == 0 with input as plan(["no-op"])
}

test_plan_without_resource_changes_passes if {
    count(deny) == 0 with input as {}
}

test_each_destroyed_resource_is_reported if {
    msgs := deny with input as {"resource_changes": [
        {"address": "a.one", "change": {"actions": ["delete"]}},
        {"address": "a.two", "change": {"actions": ["update"]}},
        {"address": "a.three", "change": {"actions": ["delete", "create"]}},
    ]}
    count(msgs) == 2
}
