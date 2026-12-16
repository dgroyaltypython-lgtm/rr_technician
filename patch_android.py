from pathlib import Path
import re

root = Path(__file__).resolve().parent
choices = [root / "android" / "app" / "build.gradle.kts", root / "android" / "app" / "build.gradle"]
script = next((p for p in choices if p.exists()), None)
if script is None:
    raise SystemExit("Android Gradle app file not found. Run flutter create --platforms=android first.")
source = script.read_text(encoding="utf-8")
source, count_kts = re.subn(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = 24", source)
source, count_groovy = re.subn(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion 24", source)
if count_kts + count_groovy == 0 and not re.search(r"minSdk\s*=\s*24|minSdkVersion\s+24", source):
    raise SystemExit("Could not find Flutter minSdk setting to update. Inspect " + str(script))
script.write_text(source, encoding="utf-8")
print(f"Android minSdk 24 configured in {script}")
