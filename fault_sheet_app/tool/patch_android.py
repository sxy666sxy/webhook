"""为 flutter create 生成的 Android 工程补齐应用名、网络权限、图标与可选签名。"""

from pathlib import Path
import shutil

root = Path(__file__).resolve().parents[1]

# 1. 应用名与网络权限（Webhook 提交需要 INTERNET）。
manifest = root / 'android/app/src/main/AndroidManifest.xml'
text = manifest.read_text(encoding='utf-8')
text = text.replace('android:label="fault_sheet_app"', 'android:label="故障快录"')
if 'android.permission.INTERNET' not in text:
    text = text.replace(
        '<application',
        '    <uses-permission android:name="android.permission.INTERNET" />\n\n    <application',
        1,
    )
manifest.write_text(text, encoding='utf-8')

# 2. 自定义应用图标。
for src in (root / 'tool/icons').glob('mipmap-*'):
    dst = root / 'android/app/src/main/res' / src.name
    dst.mkdir(parents=True, exist_ok=True)
    shutil.copy2(src / 'ic_launcher.png', dst / 'ic_launcher.png')
    shutil.copy2(src / 'ic_launcher.png', dst / 'ic_launcher_round.png')

# 去掉自适应图标 XML，让各版本都使用上面的 PNG。
for folder in (root / 'android/app/src/main/res').glob('mipmap-anydpi*'):
    for f in folder.glob('ic_launcher*'):
        f.unlink()

# 3. 如果提供了发布签名环境变量则使用它，否则仍可打 release 包（debug 签名）。
gradle = root / 'android/app/build.gradle.kts'
text = gradle.read_text(encoding='utf-8')
if 'FAULT_KEYSTORE_PATH' not in text:
    if 'signingConfigs {' not in text:
        needle = '    buildTypes {'
        insert = '''    signingConfigs {
        create("release") {
            val keyPath = System.getenv("FAULT_KEYSTORE_PATH")
            if (keyPath != null) {
                storeFile = file(keyPath)
                storePassword = System.getenv("FAULT_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("FAULT_KEY_ALIAS")
                keyPassword = System.getenv("FAULT_KEY_PASSWORD")
            }
        }
    }

'''
        text = text.replace(needle, insert + needle, 1)
    text = text.replace(
        'signingConfig = signingConfigs.getByName("debug")',
        'signingConfig = if (System.getenv("FAULT_KEYSTORE_PATH") != null) signingConfigs.getByName("release") else signingConfigs.getByName("debug")',
    )
    gradle.write_text(text, encoding='utf-8')

print('patched label, icon, INTERNET permission, signing config')
