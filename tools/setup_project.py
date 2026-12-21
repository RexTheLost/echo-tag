"""One-time setup: project.godot, export preset and tools adapted from lyrian-fighter (read only), plus the icon."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = Path("D:/AI/lyrian-fighter")


def put(rel, text):
    """Write a project text file with unix newlines."""
    with open(ROOT / rel, "w", encoding="utf8", newline="\n") as f:
        f.write(text)


def icon():
    """Draw the app icon: rings around a small glaring seeker."""
    im = Image.new("RGB", (1024, 1024), (5, 6, 10))
    d = ImageDraw.Draw(im)
    for r, a in ((430, 90), (330, 150), (230, 220)):
        d.ellipse((512 - r, 512 - r, 512 + r, 512 + r), outline=(70 * a // 220, 215 * a // 220, 255 * a // 220), width=26)
    d.ellipse((420, 420, 604, 604), fill=(255, 96, 40))
    d.ellipse((455, 470, 490, 520), fill=(5, 6, 10))
    d.ellipse((534, 470, 569, 520), fill=(5, 6, 10))
    im = Image.blend(im, im.filter(ImageFilter.GaussianBlur(22)), 0.35).resize((256, 256))
    im.save(ROOT / "icon.png")
    im.save(ROOT / "icon.ico", sizes=[(16, 16), (32, 32), (48, 48), (256, 256)])


for folder in ("game", "sound", "actors", "ui", "shaders", "tools", "tests", "docs", "assets/sfx"):
    (ROOT / folder).mkdir(parents=True, exist_ok=True)
src = (SRC / "project.godot").read_text(encoding="utf8")
bindings = src[src.index("[input]"):src.index("[debug]")]
put("project.godot", """; Engine configuration file.
config_version=5

[application]

config/name="Echo Tag"
config/version="0.1.0"
config/description="Hide and seek in the dark, where sound is the only light."
run/main_scene="res://game/main.tscn"
config/features=PackedStringArray("4.7", "Forward Plus")
config/icon="res://icon.png"
config/windows_native_icon="res://icon.ico"
boot_splash/bg_color=Color(0, 0, 0, 1)
boot_splash/show_image=false

[autoload]

Settings="*res://ui/settings.gd"
Controls="*res://ui/controls.gd"
Sound="*res://sound/sound_bus.gd"

[display]

window/size/viewport_width=1600
window/size/viewport_height=900
window/stretch/mode="canvas_items"
window/stretch/aspect="expand"

[physics]

common/physics_ticks_per_second=60
common/max_physics_steps_per_frame=4

[rendering]

anti_aliasing/quality/msaa_3d=2
shader_compiler/shader_cache/enabled=false
rendering_device/pipeline_cache/enable=false
environment/defaults/default_clear_color=Color(0, 0, 0, 1)

""" + bindings + """[debug]

gdscript/warnings/integer_division=0
file_logging/enable_file_logging=false
file_logging/enable_file_logging.pc=false
""")
put("export_presets.cfg", (SRC / "export_presets.cfg").read_text(encoding="utf8").replace("Lyrian Fighter", "Echo Tag"))
index = (SRC / "tools/code_index.py").read_text(encoding="utf8")
put("tools/code_index.py", index.replace("LYRIAN FIGHTER", "ECHO TAG").replace("# lyrian-fighter/", "# echo-tag/")
    .replace('("sim", "net", "lyrian", "ui", "tools", "tests")', '("game", "sound", "actors", "ui", "tools", "tests")'))
build = (SRC / "tools/build_exe.py").read_text(encoding="utf8").replace("Lyrian Fighter", "Echo Tag")
build = build[:build.index("sys.path.insert")] + build[build.index('print(f"built'):]
doc_end = build.index("usage:")
put("tools/build_exe.py", '"""Build the Windows exe: build/Echo Tag.exe (one file).\n' + build[doc_end:])
put(".gitignore", ".godot/\nbuild/\nsaves/\ntests/out/\n*.tmp\n")
icon()
print("project set up in", ROOT)
