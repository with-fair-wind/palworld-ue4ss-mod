ue4ss_add_mod(PalworldEditor
    src/mod/dllmain.cpp
    src/mod/editor_ui.cpp
    src/common/function_hook_registry.cpp
    src/game/pal_base_camp_reflection.cpp
    src/items/item_ui.cpp
    src/items/stack_limit_gateway.cpp
    src/skills/pal_skills.cpp
    src/skills/skill_ui.cpp
    src/grappling_hook/grapple_cooldown_gateway.cpp
    src/base_resource_sharing/pal_base_resource_runtime.cpp
    src/base_resource_sharing/pal_base_resources.cpp
    src/base_resource_sharing/base_resource_ui.cpp
    src/pal_identity/pal_identity.cpp
    src/pal_identity/pal_identity_ui.cpp
    src/pal_stats/pal_stats.cpp
    src/pal_stats/stat_ui.cpp
    src/pal_remote_palbox/remote_palbox_runtime.cpp
    src/pal_remote_palbox/remote_palbox_ui.cpp
    src/pal_revive/pal_revive.cpp
    src/capture_override/capture_override_runtime.cpp
    src/capture_override/capture_override_ui.cpp
    src/fishing_boost/fishing_boost_gateway.cpp
    src/fishing_boost/fishing_boost_ui.cpp
    src/revive_timer/revive_timer_gateway.cpp
    src/revive_timer/revive_timer_ui.cpp
    src/waypoint_teleport/waypoint_teleport_runtime.cpp
    src/waypoint_teleport/waypoint_teleport_ui.cpp
)

ue4ss_add_test(PalworldEditorTests PalworldEditor.SkillEditor
    tests/skill_editor_tests.cpp)
ue4ss_add_test(PalworldEditorCommonTests PalworldEditor.Common
    tests/player_state_gate_tests.cpp)
ue4ss_add_test(PalworldEditorModLifecycleTests PalworldEditor.ModLifecycle
    tests/unload_cleanup_scheduler_tests.cpp)
ue4ss_add_test(PalworldEditorBaseResourceSharingTests PalworldEditor.BaseResourceSharing
    tests/base_resource_sharing_tests.cpp)
ue4ss_add_test(PalworldEditorRemotePalboxTests PalworldEditor.RemotePalbox
    tests/remote_palbox_tests.cpp)
ue4ss_add_test(PalworldEditorCaptureOverrideTests PalworldEditor.CaptureOverride
    tests/capture_override_tests.cpp)
ue4ss_add_test(PalworldEditorReviveTimerTests PalworldEditor.ReviveTimer
    tests/revive_timer_tests.cpp)
ue4ss_add_test(PalworldEditorFishingBoostTests PalworldEditor.FishingBoost
    tests/fishing_boost_tests.cpp)
ue4ss_add_test(PalworldEditorWaypointTeleportTests PalworldEditor.WaypointTeleport
    tests/waypoint_teleport_tests.cpp)

target_link_libraries(PalworldEditor PRIVATE modfw::platform)
