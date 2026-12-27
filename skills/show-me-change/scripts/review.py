#!/usr/bin/env python3
import os
import shutil
import sys
from pathlib import Path

command = shutil.which("show-me-change") or Path.home() / ".local/bin/show-me-change"
if not Path(command).is_file():
    sys.exit("请在独立的 show-me-change 应用仓库运行 bash scripts/install.sh。")
os.execv(command, [str(command), *sys.argv[1:]])
