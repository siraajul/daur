# Renders design/app-icon.html to PNGs with headless Chrome, plus the iOS dark and tinted icons.
# Then: dart run flutter_launcher_icons && dart run flutter_native_splash:create
#   python3 design/render_icons.py
import pathlib, subprocess, tempfile
CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
here = pathlib.Path(__file__).resolve().parent
ios = here.parent / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
OUT = {
    'app-icon': here / 'app-icon.png',
    'app-icon-foreground': here / 'app-icon-foreground.png',
    'app-icon-monochrome': here / 'app-icon-monochrome.png',
    'app-splash': here / 'app-splash.png',
    'app-splash-dark': here / 'app-splash-dark.png',
    'app-icon-dark': ios / 'Icon-App-1024x1024-dark.png',
    'app-icon-tinted': ios / 'Icon-App-1024x1024-tinted.png',
}
with tempfile.TemporaryDirectory() as prof:
    for name, out in OUT.items():
        subprocess.run([CHROME, '--headless=new', f'--user-data-dir={prof}', '--hide-scrollbars', '--force-device-scale-factor=1',
                        '--window-size=1024,1024', '--default-background-color=00000000', f'--screenshot={out}',
                        f'file://{here}/app-icon.html#{name}'], check=True, capture_output=True)
        print(out.relative_to(here.parent))
