#!/bin/bash

set -euo pipefail

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_dir"

node tests/model.test.js
node tests/marks.test.js
node tests/stress.test.js
bash tests/check-qml.sh
omarchy plugin validate .

python3 -B tests/PrivateService.test.py
python3 -B tests/FullBar.test.py
