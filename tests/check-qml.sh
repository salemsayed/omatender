#!/bin/bash

set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
probe_dir=$(mktemp -d)
trap 'rm -rf -- "$probe_dir"' EXIT

cp -R /usr/share/omarchy/shell/Commons "$probe_dir/Commons"
cp -R /usr/share/omarchy/shell/Ui "$probe_dir/Ui"
cp "$repo_dir/Omatender.js" "$probe_dir/Omatender.js"
cp "$repo_dir/Service.qml" "$probe_dir/Service.qml"
cp "$repo_dir/BarWidget.qml" "$probe_dir/BarWidget.qml"
cp "$repo_dir/Panel.qml" "$probe_dir/Panel.qml"
cp "$repo_dir/WidgetGrid.qml" "$probe_dir/WidgetGrid.qml"
cp "$repo_dir/tests/qml/ServiceHarness.qml" "$probe_dir/ServiceHarness.qml"
cp "$repo_dir/tests/qml/BarWidgetHarness.qml" "$probe_dir/BarWidgetHarness.qml"
cp "$repo_dir/tests/qml/ModelHarness.qml" "$probe_dir/ModelHarness.qml"
cp "$repo_dir/tests/qml/AnimationHarness.qml" "$probe_dir/AnimationHarness.qml"
cp "$repo_dir/tests/qml/RightAnchorHarness.qml" "$probe_dir/RightAnchorHarness.qml"
cp "$repo_dir/tests/qml/InteractionHarness.qml" "$probe_dir/InteractionHarness.qml"
cp "$repo_dir/tests/qml/InteractionModesHarness.qml" "$probe_dir/InteractionModesHarness.qml"
cp "$repo_dir/tests/qml/TrayIntegrationHarness.qml" "$probe_dir/TrayIntegrationHarness.qml"
cp "$repo_dir/tests/qml/DragHarness.qml" "$probe_dir/DragHarness.qml"
cp "$repo_dir/tests/qml/BehaviorHarness.qml" "$probe_dir/BehaviorHarness.qml"
cp "$repo_dir/tests/qml/PickerHarness.qml" "$probe_dir/PickerHarness.qml"
cp "$repo_dir/tests/qml/GridHarness.qml" "$probe_dir/GridHarness.qml"
cp "$repo_dir/tests/qml/ReconcileHarness.qml" "$probe_dir/ReconcileHarness.qml"
cp "$repo_dir/tests/qml/PickerStressHarness.qml" "$probe_dir/PickerStressHarness.qml"
cp "$repo_dir/tests/qml/LifecycleStressHarness.qml" "$probe_dir/LifecycleStressHarness.qml"
cp "$repo_dir/tests/qml/StatusStressHarness.qml" "$probe_dir/StatusStressHarness.qml"

timeout 5 quickshell --no-color --path "$probe_dir/ModelHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/AnimationHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/RightAnchorHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/InteractionHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/InteractionModesHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/TrayIntegrationHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/DragHarness.qml"
timeout 6 quickshell --no-color --path "$probe_dir/BehaviorHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/PickerHarness.qml"
timeout 15 quickshell --no-color --path "$probe_dir/GridHarness.qml"
timeout 15 quickshell --no-color --path "$probe_dir/ReconcileHarness.qml"
timeout 7 quickshell --no-color --path "$probe_dir/PickerStressHarness.qml"
timeout 12 quickshell --no-color --path "$probe_dir/LifecycleStressHarness.qml"
timeout 7 quickshell --no-color --path "$probe_dir/StatusStressHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/ServiceHarness.qml"
timeout 5 quickshell --no-color --path "$probe_dir/BarWidgetHarness.qml"
