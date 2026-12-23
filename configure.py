#!/usr/bin/env python3
"""configure.py -- emit ./build.ninja, the whole project as one ninja graph.

Bare `ninja` builds and tests everything: the default targets are the
ROM, every generated savestate (the game played once from power-on, each
leg Continuing the save the run before it made), every suite test's
result, every audit and every selftest.  `ninja release` is all of that
plus the release preflights (the drift gate among them), the BPS patch,
the zip and the Android patcher APK.  `ninja chain` is the play from
power-on to its last state alone.  Those are the only aliases; any partial
need is a real output path
(`ninja build/states/vargas_entry.mss.lua`,
`ninja build/results/suite/battle_break.ok`, `ninja ff6/rom/ff6-en.sfc`).
Parallelism is ninja's own, unbounded; emulator-running commands are
prefixed with nice(1).

Structure of the graph (all paths relative to the repo root; run `ninja`
from the root):

  ff6 assets     tracked-source encoders: text json -> .dat/.inc, mml ->
                 song/sfx .asm, monster stencils, lzss compression, the SPC
                 program.  They write tracked paths (committed outputs; a
                 build from a clean git tree reproduces them byte-for-byte).
                 Never `ninja -t clean`: it deletes those tracked outputs,
                 and the encoders update several of them in place
                 (update_array_inc.py asserts the .inc exists), so the tree
                 can no longer build.  A clean build means a clean git tree
                 (`git status` empty), not a cleaned build directory.
  ff6 objects    ca65 with --create-dep; depfiles are rebased to root-relative
                 paths (tools/build/rebase_depfile.py) because ca65 runs with
                 cwd=ff6 and ninja resolves depfile paths against the root.
  ROM            ff6-en.sfc via tools/build/link_rom.sh, which stamps the
                 version fields from VERSION (tools/build/rom_version.py).
  build/ot6.sfc  copy_if_changed of ff6-en.sfc: mtime bumps with unchanged
                 bytes prune everything downstream (restat).  Everything
                 that binds to the ROM (states, suite results, checks)
                 depends on its identity copy instead
                 (copy_if_rom_identity_changed: the version fields masked),
                 so a VERSION bump re-runs only what reads those fields.
  savestates     the story graph, embedded from
                 tools/tests/lib/savestate_ninja.py (the same data file,
                 tools/tests/savestate_graph.py, drives it): one run per
                 leg, and at a cut the producer's run captures the save the
                 next leg Continues (build/checkpoints/<key>/).
  suite          one edge per `-- @suite` test.  A test whose fixture is
                 missing builds the fixture, and the release artifact
                 depends on every test's .ok, so "everything ran" is graph
                 structure.
  checks         the selftests and audits, each with its real inputs, so an
                 unchanged tree re-runs none of them.
  release        preflights (branch, README version, real notes), the BPS
                 patch, the zip, and the Android patcher APK with its
                 checks (`ninja release`; needs the JDK, the Android SDK
                 and the signing key, which bare `ninja` does not).

Regeneration: the `configure` edge below re-runs this script when it, the
graph data, VERSION, or any globbed directory changes (the depfile lists
every file AND directory this script read, so adding a test or a source
file re-configures).
"""

import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "tools" / "tests" / "lib"))
import savestate_ninja as sn  # noqa: E402
sys.path.insert(0, str(ROOT / "tools" / "build"))
import rom_version  # noqa: E402

VERSION = (ROOT / "VERSION").read_text().strip()
# The one VERSION grammar (tools/build/rom_version.py check_version): the APK
# versionCode and the ROM's 15-cell version field both need it, so a VERSION
# outside it fails here, before anything builds.
try:
    rom_version.check_version(VERSION)
except ValueError as e:
    sys.exit(f"configure.py: {e}")
BASE = "Final Fantasy III (USA).sfc"
BASE_SHA1 = "4f37e4274ac3b2ea1bedb08aa149d8fc5bb676e7"

read_deps = set()   # every file/dir this script consulted -> configure.d


def glob(pattern, base="."):
    basep = ROOT / base
    hits = sorted(str(p.relative_to(ROOT)) for p in basep.glob(pattern)
                  if p.is_file())
    # record the dirs the glob walked, so an added/removed file (which bumps
    # the dir mtime) re-runs configure
    # (the parent dirs, not `base` itself: ff6/'s own mtime bumps every time
    # a ROM link creates and removes temp_lz, which would re-run configure
    # on every build for nothing)
    for p in hits:
        read_deps.add(str(Path(p).parent))
    return hits


def esc(path):
    """ninja path escaping: spaces only (no $ or : in any path here)."""
    return path.replace("$", "$$").replace(" ", "$ ")


class Writer:
    def __init__(self):
        self.lines = []

    def __call__(self, s=""):
        self.lines.append(s)

    def edge(self, outs, rule, ins=(), implicit=(), order=(), **vars):
        outs = " ".join(esc(o) for o in outs)
        parts = [f"build {outs}: {rule}"]
        if ins:
            parts.append(" " + " ".join(esc(i) for i in ins))
        if implicit:
            parts.append(" | " + " ".join(esc(i) for i in implicit))
        if order:
            parts.append(" || " + " ".join(esc(i) for i in order))
        self("".join(parts))
        for k, v in vars.items():
            if v:
                self(f"  {k} = {v}")


w = Writer()

# ---------------------------------------------------------------- header --
w("# AUTOGENERATED by configure.py -- do not edit.  `ninja` regenerates it.")
w("ninja_required_version = 1.3")
w("builddir = build/ninja")
w()
# the lab levers never reach a graph run (#548): this rule runs the tagged
# suites, the golden saves, the negatives and the instruments
w("rule sh")
w(f"  command = {sn.LAB_UNSET_SH} $cmd")
w("  description = $desc")
w()
w("# copy_if_changed: re-runs on any mtime bump, rewrites only on a byte")
w("# change; restat = 1 prunes everything downstream when it did not.")
w("rule copy_if_changed")
w("  command = mkdir -p $$(dirname $out) && { cmp -s $in $out || cp $in $out; }")
w("  description = copy_if_changed $in")
w("  restat = 1")
w()
w("# ca65 runs with cwd=ff6 (sources use ff6-relative include/incbin paths);")
w("# the depfile it writes is therefore ff6-relative and gets rebased to the")
w("# repo root before ninja parses it (deps = gcc).")
w("rule ca65")
w("  command = cd ff6 && ca65 $flags --create-dep $rawdep -l $lst $src -o $obj"
  " && cd .. && python3 tools/build/rebase_depfile.py ff6 $depfile")
w("  depfile = $depfile")
w("  deps = gcc")
w("  description = ca65 $obj")
w()
sn.emit_state_rules(w)
# #344/#363: the play from power-on is one serial line and it is the build's
# critical path, so its next run must never wait behind side work.  Two
# things could hold it: a -j slot and one of the machine's emulator slots
# (run.sh holds one per run, lib/emu_slot.py: the machine's own setting, else
# its CPU count).  Everything else that runs an emulator (suites, branch
# states, `ninja quick`) shares this pool, one short of the emulator slots,
# so one slot is always left for the line, and ninja's default -j (cores +
# 2) is above the pool's depth.  (Ninja 1.13 ranks ready edges by downstream
# edge count, not by duration, so a ready line edge goes first anyway; the
# pool is what keeps a slot free for it.)
import emu_slot  # noqa: E402
w("pool side")
w(f"  depth = {max(1, emu_slot.slots() - 1)}")
# the setting is read here, at configure time: a change to it re-configures
# (only an existing file can be a dependency; one created later is seen at
# the next re-configure)
if Path(emu_slot.CONF).is_file():
    read_deps.add(emu_slot.CONF)
w()
w("# One suite test: compose, boot Mesen headless, publish the log, touch the")
w("# ok.  $env carries the per-test environment (dirty-RAM pins, checkpoint")
w("# batteries, coverage artifact dirs); the separating space lives here.")
w("rule suitetest")
w(f"  command = $env {sn.LAB_UNSET} nice tools/build/run_suite_test.sh $test $out")
w("  description = suite $test")
w()

# -------------------------------------------------------- copy_if_changed --
copy_if_changed_edges = {}


def copy_if_changed_from(src):
    dep = f"build/ninja/src/{src}"
    copy_if_changed_edges[dep] = src
    return dep


# ------------------------------------------------------------- ff6 assets --
generated = []          # order-only gate for every object: encoders ran first
codec = ["ff6/tools/encode_text.py"] + glob("tools/romtools/*.py", "ff6") \
    + glob("tools/char_table/*.json", "ff6")

text_edges = []
dlg = {"ff6/src/text/dlg1_en.json", "ff6/src/text/dlg2_en.json"}
for j in glob("src/text/*_en.json", "ff6") + ["ff6/src/text/mte_tbl_jp.json"]:
    if j in dlg:
        continue
    import json as _json
    spec = _json.loads((ROOT / j).read_text())
    read_deps.add(j)
    dat = j[:-len(".json")] + ".dat"
    outs = [dat]
    if "inc_path" in spec:
        outs.append("ff6/" + spec["inc_path"])
    w.edge(outs, "sh", [j], implicit=codec,
           cmd=f"cd ff6 && python3 tools/encode_text.py {j[len('ff6/'):]}",
           desc=f"encode_text {j}")
    generated += outs
# the dlg pair: split, encode both, recombine -- one edge, both dats out.
# split/combine rewrite the json INPUTS in place (strings migrate across the
# two-file boundary and back, byte-identically).  The edge saves each json
# with its mtime first and, when combine gives the same bytes back, restores
# that mtime, so the build leaves its own inputs as it found them and a
# clean `ninja -n` afterwards has nothing to do (#426).  The inputs still
# arrive through copy_if_changed edges, so a combine that did change bytes
# costs one more pass rather than a cycle.
DLG_SAVE = "../build/ninja/dlg-in"
w.edge(["ff6/src/text/dlg1_en.dat", "ff6/src/text/dlg2_en.dat",
        "ff6/include/text/dlg1_en.inc", "ff6/include/text/dlg2_en.inc"],
       "sh", [copy_if_changed_from(j) for j in sorted(dlg)],
       implicit=codec + ["ff6/tools/fix_dlg.py"],
       cmd=f"cd ff6 && mkdir -p {DLG_SAVE}"
           f" && cp -p src/text/dlg1_en.json src/text/dlg2_en.json {DLG_SAVE}/"
           " && python3 tools/fix_dlg.py split en"
           " && python3 tools/encode_text.py src/text/dlg1_en.json"
           " && python3 tools/encode_text.py src/text/dlg2_en.json"
           " && python3 tools/fix_dlg.py combine en"
           " && for j in dlg1_en.json dlg2_en.json; do"
           f" if cmp -s {DLG_SAVE}/$$j src/text/$$j;"
           f" then touch -r {DLG_SAVE}/$$j src/text/$$j; fi; done"
           # split AND combine rewrite the dlg json INPUTS in place (strings
           # migrate across the two-file boundary and back), so without this
           # the inputs are always newer than the outputs and the edge re-runs
           # forever -- the old Makefile rule ended with the same touch.
           " && touch src/text/dlg1_en.dat src/text/dlg2_en.dat"
           " include/text/dlg1_en.inc include/text/dlg2_en.inc",
       desc="encode dlg1/dlg2")
generated += ["ff6/src/text/dlg1_en.dat", "ff6/src/text/dlg2_en.dat",
              "ff6/include/text/dlg1_en.inc", "ff6/include/text/dlg2_en.inc"]

w.edge(["ff6/src/menu/menu_text_en.inc.raw"], "sh",
       ["ff6/src/menu/menu_text_en.inc"],
       implicit=["ff6/tools/encode_menu_text.py"],
       cmd="cd ff6 && python3 tools/encode_menu_text.py"
           " src/menu/menu_text_en.inc",
       desc="encode_menu_text en")
generated += ["ff6/src/menu/menu_text_en.inc.raw"]

for mml in glob("src/sound/song_script/*.mml", "ff6"):
    asm = mml[:-len(".mml")] + ".asm"
    w.edge([asm], "sh", [mml],
           implicit=["ff6/tools/encode_mml.py",
                     "ff6/tools/romtools/bytes_to_asm.py"],
           cmd=f"cd ff6 && python3 tools/encode_mml.py {mml[len('ff6/'):]}",
           desc=f"encode_mml {Path(mml).stem}")
    generated.append(asm)
for mml in glob("src/sound/sfx_script/*.mml", "ff6"):
    asm = mml[:-len(".mml")] + ".asm"
    w.edge([asm], "sh", [mml],
           implicit=["ff6/tools/encode_sfx.py"],
           cmd=f"cd ff6 && python3 tools/encode_sfx.py {mml[len('ff6/'):]}",
           desc=f"encode_sfx {Path(mml).stem}")
    generated.append(asm)

# Monster .trm/.stn pairs are ripped ROM data, tracked and consumed as-is;
# they are NOT regenerated here.  monster_stencil.py's zero-tile trim is not
# display-equivalent to Square's own choices -- regenerating ghosttrain's
# pair dropped a kept-but-empty tile and the Phantom Train fight froze with
# the train's sprite never arriving.  Run the tool by hand only for a
# monster graphic that was actually edited, and verify that fight in-game.

# lzss: the same two source classes the old Makefile derived from tracked
# sources (sprintf-consumed directories and literal incbin paths)
LZ_SPRINTF_DIRS = [
    "src/field/map_tile_prop", "src/field/map_tileset",
    "src/field/overlay_prop", "src/field/sub_tilemap",
    "src/gfx/battle_bg_tiles", "src/gfx/battle_bg_gfx",
    "src/gfx/map_gfx_bg3", "src/gfx/map_anim_gfx_bg3",
]
LZ_LITERAL = [
    "src/gfx/airship1.4bpp", "src/gfx/airship2.4bpp",
    "src/gfx/attack_mode7.4bpp", "src/gfx/attack_mode7.scr",
    "src/gfx/credits.4bpp", "src/gfx/ending_font.2bpp",
    "src/gfx/ending1.4bpp", "src/gfx/ending2.4bpp", "src/gfx/ending3.4bpp",
    "src/gfx/ending4.4bpp", "src/gfx/ending5.4bpp",
    "src/gfx/floating_cont.4bpp", "src/gfx/magitek_train.cgx",
    "src/gfx/minimap_1.4bpp", "src/gfx/minimap_2.4bpp",
    "src/gfx/ruin_cutscene.4bpp",
    "src/gfx/status_en.4bpp", "src/gfx/status_jp.4bpp",
    "src/gfx/title_opening_en.4bpp", "src/gfx/title_opening_jp.4bpp",
    "src/gfx/vector_approach.4bpp", "src/gfx/vector_approach.scr",
    "src/gfx/world_1_bg.4bpp", "src/gfx/world_2_bg.4bpp",
    "src/gfx/world_3_bg.4bpp", "src/gfx/world_3.pal",
    "src/gfx/world_anim_sprite.4bpp", "src/gfx/world_misc_sprite.4bpp",
    "src/gfx/world_backdrop.4bpp", "src/gfx/world_backdrop.scr",
    "src/gfx/world_choco_1.4bpp", "src/gfx/world_choco_2.4bpp",
    "src/world/world_1_tilemap.dat", "src/world/world_2_tilemap.dat",
    "src/world/world_3_tilemap.dat",
]
lz_srcs = []
for d in LZ_SPRINTF_DIRS:
    lz_srcs += [f for f in glob(f"{d}/*", "ff6") if not f.endswith(".lz")]
lz_srcs += [f"ff6/{p}" for p in LZ_LITERAL if (ROOT / "ff6" / p).is_file()]
for src in lz_srcs:
    w.edge([src + ".lz"], "sh", [src],
           implicit=["ff6/tools/ff6_lzss.py"],
           cmd=f"cd ff6 && python3 tools/ff6_lzss.py {src[len('ff6/'):]}"
               f" {src[len('ff6/'):]}.lz",
           desc=f"lzss {Path(src).name}")
    generated.append(src + ".lz")

# the SPC program (assembled + linked separately, then .incbin'd by sound)
w.edge(["ff6/obj/ff6-spc.o"], "ca65", ["ff6/src/sound/ff6-spc.asm"],
       order=generated,
       flags="-g -I include", rawdep="obj/ff6-spc.d",
       depfile="ff6/obj/ff6-spc.d", lst="obj/ff6-spc.lst",
       src="src/sound/ff6-spc.asm", obj="obj/ff6-spc.o")
w.edge(["ff6/src/sound/ff6-spc.dat"], "sh",
       ["ff6/cfg/ff6-spc.cfg", "ff6/obj/ff6-spc.o"],
       cmd="cd ff6 && ld65 -o src/sound/ff6-spc.dat -C cfg/ff6-spc.cfg"
           " obj/ff6-spc.o",
       desc="link ff6-spc.dat")
generated.append("ff6/src/sound/ff6-spc.dat")

# ------------------------------------------------------------ ff6 objects --
MODULES = ["field", "btlgfx", "battle", "menu", "sound", "cutscene",
           "event", "world", "gfx", "text"]
EN_FLAGS = "-g -I include -D LANG_EN=1 -D ROM_VERSION=0"
inc_files = glob("include/*.inc", "ff6") + glob("include/*/*.inc", "ff6")


def module_obj(mod, obj, flags):
    srcs = glob(f"src/{mod}/*", "ff6") + glob(f"src/{mod}/*/*", "ff6")
    srcs = [s for s in srcs if not s.endswith((".lz", ".lst", ".d"))]
    w.edge([f"ff6/obj/{obj}.o"], "ca65", [f"ff6/src/{mod}/{mod}_main.asm"],
           implicit=srcs + inc_files, order=generated,
           flags=flags, rawdep=f"obj/{obj}.d",
           depfile=f"ff6/obj/{obj}.d", lst=f"obj/{obj}.lst",
           src=f"src/{mod}/{mod}_main.asm", obj=f"obj/{obj}.o")
    return f"ff6/obj/{obj}.o"


objs_en = [module_obj(m, f"{m}_en", EN_FLAGS) for m in MODULES]

# ---------------------------------------------------------------- ROMs -----
def rom_edge(out, objs):
    rel = [o[len("ff6/"):] for o in objs]
    w.edge([out, out[:-len(".sfc")] + ".dbg", out[:-len(".sfc")] + ".map"],
           "sh", ["ff6/cfg/ff6-en.cfg"] + objs,
           implicit=["tools/build/link_rom.sh", "ff6/tools/encode_cutscene.py",
                     "ff6/tools/fix_checksum.py", "tools/build/rom_version.py",
                     "VERSION"],
           cmd=f"tools/build/link_rom.sh cfg/ff6-en.cfg {out[len('ff6/'):]} "
               + " ".join(rel),
           desc=f"link {Path(out).name}")


rom_edge("ff6/rom/ff6-en.sfc", objs_en)

# ------------------------------------------------------------- ot6 layer ---
qual = []   # every .ok the release patch depends on

w.edge(["build/checks/base_rom.ok"], "sh", [BASE],
       cmd=f'echo "{BASE_SHA1}  {BASE}" | shasum -a 1 -c - >/dev/null'
           f' && mkdir -p build/checks && touch build/checks/base_rom.ok',
       desc="verify base ROM (FF3us 1.0)")
qual.append("build/checks/base_rom.ok")

# build/ot6.sfc is a copy of the linked ROM rewritten only when its bytes
# change: a relink that produces identical bytes regenerates nothing downstream.
w.edge(["build/ot6.sfc"], "copy_if_changed", ["ff6/rom/ff6-en.sfc"])

# ------------------------------------------------------------ savestates ---
states = sn.load(ROOT)
read_deps.add(sn.GRAPH)
errors = sn.validate(states, ROOT)
if errors:
    for e in errors:
        print(f"savestate_graph: {e}", file=sys.stderr)
    sys.exit(1)
sn.emit_state_edges(w, states, ROOT, copy_if_changed_from, side_pool="side")
# Every checkpoint a run on the graph saves, and the files its capture is
# sealed into (build/checkpoints/<key>/): the cuts Continue them, the suites
# below Continue them, and the release's drift gate compares them with the
# tracked copies.
captures = sn.captures(states, ROOT)
chain_end = sn.line_end(states)
# `ninja quick`'s copies: the dev lever, never qualification (QUICK).
quick_affected = sn.emit_quick_edges(w, states, ROOT, copy_if_changed_from,
                                     side_pool="side")
# Every name a test can reference includes the `also=` siblings: a state
# like figaro_cleared is emitted by gen_edgar's edge as an also-artifact,
# and fixture_deps() filtering against primary names only would drop it,
# leaving an edge that races its fixture on a from-scratch build.
state_names = {e["state"] for e in states} \
            | {a for e in states if e["also"] for a in e["also"]}
all_stamps = [f"build/states/{e['state']}.stamp" for e in states]
all_sidecars = [f"build/states/{e['state']}.mss.lua" for e in states]

# ------------------------------------------------------------------ suite --
LIBS = list(sn.LIB_HALVES)
HARNESS = ["tools/tests/run.sh", "tools/tests/lib/compose.py",
           "tools/tests/lib/decode_b64.py", "tools/tests/lib/pin_test_saves.py",
           "tools/tests/lib/sram_checkpoint.py", "tools/build/run_suite_test.sh"]

# Tests that boot power-on under a dirty deterministic RAM fill and/or
# cold-Continue a checkpoint battery.  OT6_SRAM_CHECKPOINT names the
# capture the graph's own run made (build/checkpoints/<key>), never the
# tracked copy: the suite plays from the same save the next leg does.
TEST_ENV = {
    "battle_reveal_poweron": "OT6_RAM_POWERON=AllOnes "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/terra-returned-v1",
    # v0.65: the button map from power-on, on an all-ones console, with a
    # battery whose load menu lists slots
    "ctrl_poweron": "OT6_RAM_POWERON=AllOnes "
        "OT6_SRAM_CHECKPOINT=tools/tests/golden-saves/v0.44/wor-gau-v1",
    "battle_slotsboot":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/terra-returned-v1",
    "battle_slots":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/terra-returned-v1",
    # the v0.63 World of Balance audit: Setzer's table before Jackpot
    "battle_setzercursor":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/terra-returned-v1",
    # #346: Setzer's party on a natural boot, as battle_slots.  Its runs end
    # between 7,389 and 43,474 frames (14 runs), about 7 minutes at the
    # ~100 frames/s a loaded machine emulates, close to the 600 s default
    "battle_slotcancel": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/terra-returned-v1",
    # Mimic (#260): no fixture has Gogo, so the test Continues fire-out-v1
    # and declares a two-byte command expedient (state_write_waivers.txt)
    "battle_mimic":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #546: Shadow's hobble and pin, in Inferno's battle (party 3: CYAN,
    # SHADOW, SABIN, GOGO, beside Inferno); a long battle, played by hand
    "battle_shadowpin": "OT6_TIMEOUT=5400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kt-factory-v1",
    # #553: the trap's edges (a reflected Slow's hold, the mark cell's edge
    # rule), in the same battle
    "battle_shadowpin_edges": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kt-factory-v1",
    # #557: an arm Inferno restores after a broken death starts fresh
    "battle_rejoin_inferno": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kt-factory-v1",
    # #461: the same expedient, three bytes (Mimic, SwdTech, Slot)
    "battle_mimicboost":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #463: LOCKE's thief rows and items, boosted and not, from one battle's
    # snapshots; no write
    "battle_boostkeep": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # R refused on a Lore that moves no number (Ot6RowNoBoost's Lore arm):
    # STRAGO taught one quiet lore before the walk (declared)
    "battle_lorerefuse":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # a boost buys nothing on SABIN's Mantra: the Blitz list refuses R on
    # it, a pending point is dropped and the price is flat; no write
    "battle_mantrarefuse":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-sabin-v1",
    # #469: reach, Debilitator's steps and the last refusals, from one
    # battle's snapshots outside Kohlingen; no write
    "battle_boostreach": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kohlingen-v1",
    # #469: RELM's boosted Sketch drawing an attack with no number, outside
    # Kohlingen (Muus and Deep Eye); no write
    "battle_sketchboost": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-locke-v1",
    # #292: NUMBER 024 (7 shields) is two steps from this save point
    "battle_hudcount":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/n024-entry-save-v1",
    # Phoenix (#293): no fixture has it, so the test Continues fire-out-v1
    # and declares a one-byte esper expedient (state_write_waivers.txt)
    "battle_phoenixprice":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #327: TERRA knows Life and pays Life 3 here; no write needed
    "battle_lifefold":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #381: STRAGO is seated here and has learned no spell; a run is the
    # Continue, a walk and one to a few battles of scripted turns
    "battle_analyze": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #432: STRAGO's study, beside the Chimera on the plain east of Thamasa;
    # the Continue, a walk and up to sixteen battles
    "battle_study": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # v0.38: Siren's Bserk and STRAGO's, learned by watching, from Esper
    # Mountain's save point (Siren held, Insecares in the cave above); the
    # Continue, a walk and five to a dozen battles (about 40k frames)
    "battle_bserk": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/ultros-won-v1",
    # #538: RELM's list in the World of Balance (the list, Sketch from it,
    # Portrait, Tint), beside Esper Mountain's save point; three battles or
    # more of a scripted turn or two each
    "battle_relmkit": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/ultros-won-v1",
    # #538: her whole list in the World of Ruin (Masterpiece, Varnish,
    # Gesture and its limit, GOGO's Sketch, Underpainting, Still Life), on
    # the world map past the Zone Eater; seven battles or more, one long
    # (Still Life's 32-tick break)
    "battle_relmwor": "OT6_TIMEOUT=7200 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gogo-v1",
    # #549: LOCKE's Treasure Hunter page (moved off celes_freed onto this
    # battery), his row greyed by a Thief Glove, and one random battle where
    # his commands agree
    "menu_thiefpage": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/ultros-won-v1",
    # #549: RELM's Painter page in the field Skills menu, early (three rows
    # learned) beside Esper Mountain's save point; menus only
    "menu_painterpage":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/ultros-won-v1",
    # #549: her whole page, GOGO's with Sketch, the Fake Mustache, and one
    # random battle on the World of Ruin's map where the battle agrees
    "menu_painterpage_wor": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gogo-v1",
    # v0.65 abilities: RELM's Control with the Fake Mustache, on the World of
    # Ruin's map past the Zone Eater; the relic put on, then one or two
    # random battles
    "battle_control": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gogo-v1",
    # v0.65 abilities: GAU's Leap on the Veldt (the Falcon flown there from
    # Duncan's house), and his return; then his Rage at each tier in the
    # Veldt cave's random battles
    "battle_leap": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gau-v1",
    "battle_ragetiers": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-veldt-cave-v1",
    # v0.65 abilities: the Gold Hairpin (CELES's Ice at 0-2 points) and the
    # DragoonBoots with the Dragon Horn (SHADOW's Jump at 0 and 1), put on
    # through the Relic menu, on the World of Ruin's map by Maranda
    "battle_relics": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    # v0.65 abilities: the Punisher (RELM) and the Rune Edge (TERRA) through
    # the Equip menu, four Fights on the World of Ruin's map by Maranda
    "battle_mpcrit": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-ancient-v1",
    # v0.65 abilities: LOCKE's Steal at every tier, Filch, Bestow, the Sneak
    # Ring and the ValiantKnife, beside the Falcon south of Narshe
    "battle_lockewor": "OT6_TIMEOUT=5400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-ragnarok-v1",
    # v0.65 abilities: every lore STRAGO's battle list offers, one a battle,
    # on the World of Ruin's map past the Zone Eater
    "battle_lores": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gogo-v1",
    # v0.65 abilities: five summons on SHADOW (Ifrit, Bismark, Sraphim, Siren,
    # Golem), each stone put on through Skills > Espers, on the map by Maranda
    "battle_summons": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    # v0.65 abilities: seven spells the line never casts, one a battle, on
    # SHADOW with the stone that teaches each (Skills > Espers)
    "battle_spells": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    # v0.65 abilities: the Gem Box on CELES, one X Magic turn (Ice, Bolt), on
    # the World of Ruin's map by Maranda
    "battle_gembox": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-ancient-v1",
    # v0.65 abilities: CYAN's eight SwdTechs, each from every row it can take
    # (the loadout set in Skills > SwdTech before each round), on the World of
    # Ruin's map by Maranda; eight rounds, about ten battles
    "battle_swdtech": "OT6_TIMEOUT=7200 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    # v0.65: a numeral at rest beside a neighbour's line, its monster shaken by
    # the next swing: random battles by Maranda until one deals the case
    "battle_numsteady": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    # #382: LOCKE's Mug, Trickshot, Dismantle and Appraise, on the same plain
    # (four of his five later rows are learned there); the Continue, a walk
    # and seven or more battles of one scripted turn each
    "battle_lockekit": "OT6_TIMEOUT=5400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #382: his divine, Master's Mark, once the Air Force is behind him
    "battle_mastersmark": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    # #319: SETZER's kit, played in Darill's Tomb's east room from the
    # battery cut on its save point (SETZER back in the World of Ruin, so
    # Jackpot is learned).  A run is the Continue, a walk and one to four
    # battles: 6-30k frames (battle_jackpot plays Dullahan from wor_grave)
    # battle_jackpot: three passes and a bounded search (at most 320
    # candidates, about 2,800 frames each)
    "battle_jackpot": "OT6_TIMEOUT=9000",
    "battle_cointoss": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    "battle_hiredhelp": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    "battle_setzergrey": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    "battle_gprain": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    "battle_hirerefund": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # battle_passretarget: 3-21 battles over its entry variations (11k-85k
    # frames, build/attempts/wt/pass-retarget/sweep/), more when the
    # re-split takes its ten crowds
    "battle_passretarget": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    "battle_setzeraim": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # #594: SETZER's row lost before it runs returns to the plan (two arms
    # from one window: the Continue, a walk, one battle played twice)
    "battle_setzerlost": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    "battle_passside": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # #451: SABIN's Pummel and EDGAR's Overclock refused for MP at resolve;
    # the Continue, a walk and one to four battles
    "battle_multipassfizzle": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # wt/hire-sprite: the 3 and 2 BP hires' figures (Defends bank the points)
    "battle_hirecrew": "OT6_TIMEOUT=2400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # #552: the crew's third figure, the Imp, struck (monster HP staged)
    "battle_hireimp": "OT6_TIMEOUT=2400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # coverage-v064: Hired Help's Interceptor at 3 BP (SHADOW seated by the
    # Tower's party menu) and its pincer walk with the fourth hire SHADOW
    "battle_hiretower": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    "battle_hirepincer": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kt-goddess-v1",
    # the Config screen's version tab, from the Narshe exit spawn
    "menu_configversion":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/narshe-mission-v1",
    # coverage-v064 risk 1: saves into slots 1 and 2, their Continues and
    # the battles between (thamasa-done-v1: three of the party wear espers,
    # and the battles outside Thamasa pay Magic Points)
    "save_slots": "OT6_TIMEOUT=2400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/thamasa-done-v1",
    # walks from the Narshe exit spawn into the Beginner's House
    "school":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/narshe-mission-v1",
    # the door advisor's box and the ghost's choice, from the same spawn
    "field_dialogb":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/narshe-mission-v1",
    # grinds honest world-map fights until the 1/16 Shadow-leave roll passes:
    # an 80-win cap at ~4000 frames a win is ~320k frames, ~1600 s at the
    # ~200 frames/s a loaded machine emulates; the 600 s default cap is far short
    "battle_shadowstays": "OT6_TIMEOUT=3600",
    # each budgets its encounters for EVERY encounter-counter state the
    # game can deal, not the fixture's (lib/ot6_field.lua's
    # worstCaseEncounters), so its worst case is well past the default cap
    # even though a typical run is short: classtarget's 23 lane encounters
    # plus the A/B are ~66k frames; statuses' 36 battles for 16 exposures
    # ~115k; levelup's 40-battle step list ~85k -- at the ~100 frames/s a
    # loaded machine emulates, 11 to 19 minutes
    "battle_classtarget": "OT6_TIMEOUT=3600",
    # at worst four rungs of battle 70 (the ladder's derivation is in the
    # suite): the longest prep measured is 2,663 frames and the longest rung
    # 21,147 (a rung's start to the next rung or the verdict, over 214
    # rungs), so 2,663 + 4 x 21,147 = 87,251 frames.  The slowest rate over
    # the long runs is 80.7 frames/s (the Air, heavily loaded; the Mac at
    # load 12 ran 187.5-236.2): 1,081 s.  1800 is 1.67x that
    # (build/attempts/wt/suite-honesty/brokendeath/round2/)
    # every rung fought ran to f185,970-f188,138 at ~80.7 frames/s, about
    # 2,330 s (build/attempts/wt/v026-suites/r/worstb); 2x that, rounded
    "battle_brokendeath": "OT6_TIMEOUT=4800",
    # the bench and its gate lengthen the measured battle: the longest bodies
    # measured are 27,432 frames for the first half (K6) and 9,790 for the
    # Rage half (K4), ~37k frames, 461 s at the 80.7 frames/s above, and a
    # draw that needs more fight retries spends a round (up to 3,345 frames
    # measured) per try; 1800 is 3.9x the measured body
    # (build/attempts/wt/procboost-v024/summary.txt).  The magicite case's
    # worst draw, all eleven tries measuring nothing, played the first half
    # in 88,082 frames (2,907 -> 90,989; with the Rage half's 9,790, ~97.9k
    # frames, 1,213 s at 80.7 frames/s): 1800 is 1.48x it
    # (build/attempts/wt/procboost-magicite/neg/nomeasure_k1.log.gz)
    "battle_procboost": "OT6_TIMEOUT=1800",
    # the 3-BP gate (#378): up to 16 fights for the two-kill battle, and the
    # isolation arm's up to 16 more; a fight is 2-9k frames (round b5)
    "battle_assassinate": "OT6_TIMEOUT=3600",
    # v0.27 kits (#398, #378): TERRA, EDGAR and SHADOW on the Floating
    # Continent, from the alcove's save; a run is the Continue, a walk and
    # one battle of scripted turns (3-11k frames on the branch's runs)
    # the Economizer at every boost (owner, 2026-10-26), from the save the
    # play makes by Maranda with TERRA wearing it
    # #328: the esper ladder -- Magic Points at a random battle by the opera
    # house, and the ladder's page under Skills (twelve stones owned)
    "battle_esperearn":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    # the v0.63 World of Ruin audit: a theft's gil back as it was taken, at a
    # random battle by the opera house
    "battle_stolengil":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    "battle_esperladder":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    "battle_espersigs":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    # #551: an earring rank counts as one earring piece, up to the double;
    # eight branches from one snapshot, a battle each
    "battle_esperearring": "OT6_TIMEOUT=2400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    # #550: Bahamut's Limit Break and its five-digit numerals, from the play's
    # save outside Narshe in the World of Ruin (the Ragnarok wearer's Ultima)
    "battle_limitbreak": "OT6_TIMEOUT=2400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-ragnarok-v1",
    # #534: Crusader's signature, the second weapon in the menu and its
    # swing, and the two-handed grip, against rank 4 from one snapshot
    "battle_espercrusader":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    # #534: Golem's signature covers only from a knight at half HP or more
    "battle_esperknight":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    "battle_esperconductor":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    "battle_esperconductorfight":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    # #328: Sraphim's healing +25% and full revives, TERRA's Cure, Life,
    # Potion and Fenix Down on LOCKE (battle_lifefold's snapshots)
    "battle_esperseraph":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    "battle_esperreload":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/post-opera-v1",
    "menu_esperdetail":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fire-out-v1",
    "battle_economizer": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-colosseum-v1",
    # #388: SABIN's divine, Bum Rush, from the save by Duncan's house where he
    # learns it; the Continue, a walk and two or more battles (9k frames)
    "battle_bumrush": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gau-v1",
    # #571: the breaking hit lands shielded, the later hits of its action Broken (SABIN's 1-BP Fight by Duncan's house)
    "battle_laterhits": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gau-v1",
    # #388 review: GOGO's Mimic of it under three points runs Pummel, from the
    # factory's save in Kefka's Tower (party 3: SABIN and GOGO together)
    # #554: Bum Rush's four blows play one animation (staged HP so all land)
    "battle_foldbumrush": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gau-v1",
    # #554: the Drill's strikes fold; Overclocked, two groups of two
    "battle_folddrill": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    "battle_bumrushmimic": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kt-factory-v1",
    "battle_breakspell": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    "battle_breakmonster": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    # TERRA's Ultima from the save the play makes as she rejoins (#424), and
    # the Break Blade she wears there
    "battle_ultimafold": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-terra-v1",
    "battle_breakblade": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-terra-v1",
    # #447: RELM's Ultima from Ragnarok against TERRA's folded one, from the
    # save the play makes outside Narshe with the stone on
    "battle_ragnarok": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-ragnarok-v1",
    # #269: the driver's Rage line for GAU, from the save the play makes on
    # the Veldt cave's save point with him seated
    "battle_ragedriver": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-veldt-cave-v1",
    # #270: the driver's Mimic line for GOGO, on the Dirt Dragon from the
    # wor_opera leg's snapshot at the Opera House's catwalk switch
    "battle_mimicdriver": "OT6_TIMEOUT=3600",
    # #547: GOGO's commands open their owners' kits; the cabin seats him with
    # TERRA, RELM and SHADOW beside the Falcon by Maranda, the SwordBreaker
    # the Colosseum won in his hand; five rounds of battles, the last from
    # gen_wor_leo's state after the reveal
    "battle_gogokits": "OT6_TIMEOUT=7200 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-colosseum-v1",
    # coverage-v064 gap 5: Config's Cursor on Memory across every kit list;
    # three parties seated in the Falcon's cabin by Maranda
    "battle_cursormemory": "OT6_TIMEOUT=7200 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-colosseum-v1",
    # coverage-v064 gap 16: Config's Reequip on Empty, CYAN's Genji Glove off
    "field_reequip": "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-colosseum-v1",
    # v0.65: a SwdTech picked in Retort's stance, CYAN's and GOGO's, beside the
    # Falcon by Maranda
    "battle_retort": "OT6_TIMEOUT=5400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-colosseum-v1",
    # gap 16: Battle Speed and Message Speed at their extremes, Gauge off, on the
    # world map by Figaro (the opening hours); Controller Multiple with a second
    # pad connected (OT6_PORT2, lib/pin_test_saves.py)
    "battle_configspeed": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/world-figaro-v1",
    "battle_multipad": "OT6_PORT2=1 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/world-figaro-v1",
    # gap 20: NUMBER 024 lost once, the game over and the reload, the rematch won
    "battle_bossrematch": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/n024-entry-save-v1",
    # #559: GOGO's 3-BP Mimic of an owner's plain action buys its divine
    # (Overclock, RunicBlade, Assassinate, Ultima, Study); the cabin seats
    # him with each round's owners beside the Falcon by Maranda
    "battle_gogomimic": "OT6_TIMEOUT=5400 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-colosseum-v1",
    # #476: a locked-in Dance step on another dancer's background rolls on
    # its start's ladder; the cabin seats MOG beside GOGO
    "battle_dancestep": "OT6_TIMEOUT=7200 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gogo-v1",
    # a boosted Dance opens on its rare step (owner, 2026-11-23): MOG's and
    # GOGO's starts at 0-3 BP, the stumble, later steps and an engine start,
    # from the same cabin seating
    "battle_danceopener": "OT6_TIMEOUT=7200 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-gogo-v1",
    # #478: Water Rondo offered, rolled and drawn like any dance, from the
    # save outside Nikeah after MOG learns it
    "battle_waterrondo": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/water-rondo-v1",
    # #541's sequel: MOG's Dance list and LOCKE's thief list packed, from the
    # same save (both seated, each list with a gap vanilla would show)
    "battle_densekits": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/water-rondo-v1",
    # #270: the driver's ward line (Shell) against the Dirt Dragon, from the
    # same snapshot
    "battle_wardline": "OT6_TIMEOUT=1800",
    # #271: the driver's Zinger line against Wrexsoul, from the wor_doma leg's
    # snapshot below the dream's throne
    "battle_zinger": "OT6_TIMEOUT=3600",
    # #424: a 3-BP Break on Esper Mountain's four- and five-shield bodies,
    # and RunicBlade sending a Wizard's spell back on the Narshe cliffs
    "battle_breakfour": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/esper-mtn-save-v1",
    # #540: the boost cells beside the names, sampled every frame across one
    # random battle beside Esper Mountain's save point; no write
    "battle_bpdisplay": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/ultros-won-v1",
    # #555: a spell's boost is the one its list showed (the target select's
    # spread keys move nothing); four scripted turns beside Esper Mountain's
    # save point, a battle or two
    "battle_spellboost": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/ultros-won-v1",
    # #555: R in a list adds no point the MP cannot pay for; TERRA at level 5
    # in the Figaro desert, one or two battles
    "battle_spellboost_mp": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/world-figaro-v1",
    # #556: LOCKE alone and RELM alone on Kefka's Tower's first map (the
    # Falcon's flight and party_menu 3 first); one battle each
    "battle_alonerows": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-desert-v1",
    # #593: party 1 paces Kefka's Tower's landing for a front attack of $10F (up to
    # 40 encounters run from), then one battle
    "battle_stackline": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-kt-atma-v1",
    # v0.64: a break flash, then an animation's push inside it and its pop
    # after it; random battles beside Esper Mountain's save point
    "battle_palpush": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/esper-mtn-save-v1",
    "battle_runicmonster": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-narshe-cliffs-v1",
    # #427: one Morph a battle, four battles at least (11-16k frames on the
    # branch's runs, build/attempts/wt/v029-kits/r6)
    "battle_trance": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    # #427: a Muddled TERRA's random Morphs, two arms, across battles
    "battle_morphrandom": "OT6_TIMEOUT=3600",
    "battle_overclock": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    "battle_debilitator": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/fc-alcove-v1",
    # CELES's RunicBlade, EDGAR's Bolt sent back, in Darill's Tomb's east room
    "battle_runicblade": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # CELES's rune, the Rune Knight's list and Break Blade (#563), on a staged
    # body in Darill's Tomb's east room
    "battle_spellblade": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # #563: the Rune Knight's list follows the esper CELES wears (her own,
    # Ifrit, none); three battles in the same room, the stones moved in the
    # field's Skills menu between them
    "battle_spellblade_esper": "OT6_TIMEOUT=3600 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-tomb-v1",
    # #563: "RuneKnt" in the Status screen, GOGO's command picker and the
    # battle command window, beside the Falcon by the Opera House (CELES and
    # GOGO seated); menus and one random battle
    "menu_runeknt": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-opera-v1",
    # #563: CELES's Rune Knight page in the field Skills menu, on the same
    # battery (Break Blade learned): her rows against a model, the rows
    # following her esper, GOGO's page with the command, and the row grey with
    # no runic weapon in hand; menus only
    "menu_runekntpage": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-opera-v1",
    # #563: the page before the Floating Continent, Break Blade's row locked,
    # in the Magitek Research Facility's save room; menus only
    "menu_runekntpage_wob":
        "OT6_SRAM_CHECKPOINT=build/checkpoints/mrf-save-room-v1",
    # #563: a v0.50 release save (CELES L36, Imp learned, Break not) has
    # Break by her level, in the field and in battle, with nothing written;
    # a tracked golden save, not a capture (the suite edge below)
    "save_celesbreak": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=tools/tests/golden-saves/v0.50/wor-cyan-v1",
    "battle_statuses": "OT6_TIMEOUT=3600",
    "battle_levelup": "OT6_TIMEOUT=3600",
    # an elemental shield's spell, worn and taken off, beside Jidoor (#431)
    "battle_shieldgrant": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-cyan-v1",
    # #275: the split-party mechanics in the Phoenix Cave, from the save made
    # there with the party in two; a run is the Continue, four Y switches,
    # one random battle and two walks (6,461 frames on the branch's run,
    # build/attempts/wt/v032-splitparty/lab/s1)
    "field_splitparty": "OT6_TIMEOUT=1800 "
        "OT6_SRAM_CHECKPOINT=build/checkpoints/wor-phoenix-v1",
}

# Tests about the version fields themselves (tools/build/rom_version.py):
# everything else binds to the ROM's identity, which leaves those fields
# out, so these also depend on the ROM's bytes and on VERSION, and the
# release commit's VERSION bump re-runs them on the bytes that ship.
VERSION_TESTS = {"menu_configversion", "title_version"}

# any <name>.mss reference, path-qualified or bare -- compose.py resolves
# both against build/states, so both are fixture dependencies; the filter
# against the graph's state names keeps false positives out
STATE_REF = re.compile(r"([A-Za-z0-9_]+)\.mss")


def fixture_deps(lua_path):
    text = (ROOT / lua_path).read_text(errors="replace")
    deps = []
    for fx in sorted({s for s in STATE_REF.findall(text) if s in state_names}):
        deps += [f"build/states/{fx}.mss.lua", f"build/states/{fx}.mss",
                 f"build/states/{fx}.stamp"]
    return deps


suite_tests = []
quick = []          # `ninja quick`: every suite's quick result
for f in glob("tools/tests/*.lua"):
    text = (ROOT / f).read_text(errors="replace")
    m = re.search(r"^-- @suite(.*)$", text, re.M)
    if not m:
        continue
    t = Path(f).stem
    suite_tests.append(t)
    attrs = m.group(1)
    if attrs.split() == ["golden"]:
        golden_suite = f        # one edge per golden save, below
        continue
    if attrs.split() == ["newgame"]:
        newgame_suite = f       # its own edges, below the golden saves
        continue
    if attrs.split() == ["sixcodex"]:
        sixcodex_suite = f      # its own edges, below the golden saves
        continue
    if attrs.split() == ["newcart"]:
        newcart_suite = f       # its own edges, below the golden saves
        continue
    # the emulator pin too: a test result is the emulator's as much as the
    # ROM's, so a new emulator re-runs every test, as it regenerates every state
    deps = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
            copy_if_changed_from(f)]
    deps += [copy_if_changed_from(h) for h in LIBS] + HARNESS
    deps += fixture_deps(f)
    if t in VERSION_TESTS:
        deps += ["build/ot6.sfc", "VERSION"]
    fm = re.search(r"savestate=([A-Za-z0-9_]+)", attrs)
    if fm and f"build/states/{fm.group(1)}.mss" not in deps:
        fx = fm.group(1)
        deps += [f"build/states/{fx}.mss.lua", f"build/states/{fx}.mss",
                 f"build/states/{fx}.stamp"]
    env = TEST_ENV.get(t, "")
    # a suite that Continues a release's golden save (save_celesbreak): the
    # tracked battery is its input, not a capture of the graph, and `ninja
    # quick` has nothing to swap for it
    golden_env = "OT6_SRAM_CHECKPOINT=tools/tests/golden-saves/" in env
    if golden_env:
        gdir = env.split("OT6_SRAM_CHECKPOINT=")[1].split()[0]
        deps += [f"{gdir}/manifest.json", f"{gdir}/battery.sram"]
    elif "OT6_SRAM_CHECKPOINT=" in env:
        key = env.split(f"OT6_SRAM_CHECKPOINT={sn.CAPTURE_DIR}/")[1].split()[0]
        if key not in captures:
            sys.exit(f"configure.py: {t} Continues {key}, which no run on "
                     f"the savestate graph saves")
        deps += sn.capture_inputs(ROOT, key)
    w.edge([f"build/results/suite/{t}.ok"], "suitetest", implicit=deps,
           test=t, env=env, pool="side")
    qual.append(f"build/results/suite/{t}.ok")
    # `ninja quick` (savestate_ninja.py QUICK): the suite on the quick_
    # copies of its fixtures when a cut is in their ancestry, Continuing the
    # tracked checkpoint instead of the capture; otherwise its quick result
    # is its real one.  Never qualification (docs/TESTING.md).
    fixtures = {d.split("/")[-1].split(".")[0] for d in deps
                if d.startswith("build/states/")}
    ckpt = "OT6_SRAM_CHECKPOINT=" in env and not golden_env
    if ckpt or fixtures & quick_affected:
        qdeps = [d for d in deps if not d.startswith(("build/states/",
                                                      sn.CAPTURE_DIR + "/"))]
        # OT6_STACK=quick_ prefixes every .mss the suite names, so each
        # fixture is booted by its quick_ name: a regenerated copy when a
        # cut is in its ancestry, else a plain copy of the real state
        for fx in sorted(fixtures):
            if fx not in quick_affected:
                sn.quick_copy_edge(w, fx)
            n = sn.QUICK + fx
            qdeps += [f"build/states/{n}.mss.lua", f"build/states/{n}.mss",
                      f"build/states/{n}.stamp"]
        qenv = env
        if ckpt:
            qenv = env.replace(f"OT6_SRAM_CHECKPOINT={sn.CAPTURE_DIR}/",
                               "OT6_SRAM_CHECKPOINT=tools/tests/checkpoints/")
            qdeps += [copy_if_changed_from(a)
                      for a in sn.checkpoint_inputs(ROOT, key)]
        w.edge([f"build/results/quick/{t}.ok"], "suitetest", implicit=qdeps,
               test=t, env=(f"OT6_STACK={sn.QUICK} " + qenv).strip(),
               pool="side")
        quick.append(f"build/results/quick/{t}.ok")
    else:
        quick.append(f"build/results/suite/{t}.ok")

# ------------------------------------------------------------ golden saves --
# #389: every release's saves must load on every later v1 build.  Each golden
# save (tools/tests/golden-saves/<version>/<key>, MANIFEST.json) is Continued,
# read out, saved into its slot, and Continued again on today's ROM by
# tools/tests/save_golden.lua; tools/golden_saves.py then holds the run's log
# and the battery it left to the fixture file and to the battery map in
# docs/design/save-layout.md.  The negative is a v0.44 save whose esper page
# lost its signature: the check must refuse it.  golden-saves/junk/ holds a
# v0.44 save carrying the power-on junk an all-ones console leaves (in its
# reserve and every page's): its first save must sign it and zero the
# slot's reserves, and nothing else.
GOLDEN_DIR = "tools/tests/golden-saves"
golden_common = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
                 copy_if_changed_from(golden_suite), "tools/golden_saves.py",
                 "tools/check_save_layout.py", "tools/roster.py", "tools/savestate_party.py",
                 "docs/design/save-layout.md", "tools/build/run_golden_save.sh",
                 f"{GOLDEN_DIR}/MANIFEST.json"] + \
    [copy_if_changed_from(h) for h in LIBS] + HARNESS
golden_fixtures = [str(Path(m).parent)
                   for m in sorted(glob(f"{GOLDEN_DIR}/v*/*/manifest.json"))]
golden_fixtures += [str(Path(m).parent)
                    for m in sorted(glob(f"{GOLDEN_DIR}/junk/*/manifest.json"))]
golden_fixtures.append(f"{GOLDEN_DIR}/negative/esper-unsigned-v0.44")
golden_outs = []
for fx in golden_fixtures:
    rel = fx[len(GOLDEN_DIR) + 1:]
    mode = "negative" if rel.startswith("negative/") else "check"
    out = f"build/results/golden/{rel.replace('/', '_')}.ok"
    w.edge([out], "sh", implicit=golden_common + [f"{fx}/manifest.json", f"{fx}/battery.sram"],
           cmd=f"nice tools/build/run_golden_save.sh {mode} {fx} {out}",
           desc=f"golden save {rel}", pool="side")
    qual.append(out)
    golden_outs.append(out)

# The mutant ROMs (#389): the real build with one routine returning at once,
# or a labelled seam rewritten (tools/build/mutant_rom.py; ff6-en.dbg still
# describes them).  Each must turn its run red, for the reason named.
MUTANTS = {
    # #591, an element's icon (battle_elemicons, menu_elemicons): a spell keeps
    # its dot; a weapon's is read from the spell it casts at random (ItemProp
    # +18); armour's bytes count; the cell after a full name is not taken from
    # the row; a tool in the list has no weapon type; a field spell keeps its
    # dot; the cell after a name is not cleared; BG1's icons lack their colour's
    # two bits; a price of five digits gives way
    "elemspell": ("@elemspell=a900ea", None, None),
    "elemrandom": ("@elemprop+1=12", None, None),
    "elemarmour": ("@elemweap+1=a3", None, None),
    "elemrow": ("Ot6ListTakeCell=3860", None, None),
    "elemtool": ("@elemtool=80", None, None),
    # an icon in the field's last cell, not right after the last letter (the
    # walk back over the blanks gone): the battle's lists, then the menus
    "elemgap": ("@elemback=eaeaeaea", None, None),
    "elemtypegap": ("@typeback=eaeaeaea", None, None),      # ... a tool's weapon type
    "menugap": ("@menuback=eaeaeaea", None, None),
    "menuspell": ("Ot6MenuSpellIcon=6b", None, None),
    "menustale": ("@elemclear=eaeaea", None, None),
    "menuhue": ("Ot6HueMaskTbl+2=000000000000", None, None),
    "menuprice": ("@elemprice=80", None, None),
    # an item's kind ("STRAIGHT", 8 letters) read as FF6's 7: in the field's
    # lists, the last letter gone; in battle's
    "kindmenu": ("@kindlen+1=07", None, None),
    "kindlist": ("@kindlist+1=07", None, None),
    # #592, what a grey row is short of (battle_needs): no row has a price in
    # points; the points are named before the MP; the window font's H for its B;
    # the kit window's "chosen" sound after the buzz.  a Blitz or a SwdTech
    # without its weapon type (battle_elemicons)
    "needpoints": ("Ot6KitRowPoints=a90060", None, None),
    "needmp": ("@needmp=800a", None, None),
    "needgift": ("@nogift=eaea", None, None),
    "needfont": ("_c23fcb+11=87", None, None),
    "needsound": ("@onesound=eaea", None, None),
    "kittype": ("@kittype=80", None, None),
    # Short's command window (battle_short): the name rows painted over it; the
    # next character's points in it (Row's box taken for Window's is pipdef)
    "shortmap": ("@shortmap+1=01", None, None),
    "shortlive": ("@pboxcell+1=3179", None, None),          # Row's box without them
    "shortbeam": ("@prtidle=8007", None, None),             # ... no turn under an attack
    "shortrow": ("Ot6ShortStage..Ot6PipAllies_ext/8a382a=e88a2a", None, None),
    # #593: the rows that changed painted first while Short's window is up (Ot6PipStage's @pipheld a bra)
    "shorthold": ("@pipheld=80", None, None),
    # #593: no row marked again when Short's window goes (@holdend's rows none)
    "shortstale": ("@holdend+1=00", None, None),
    # the SwdTech page (menu_swdtechpage): "Automatic" whoever picked; the help
    # line of the automatic set always; no icon; the help line not typed anew
    # when L or R changes the tech under the cursor
    "swdwords": ("Ot6LoadoutMode+3=80", None, None),
    "swdhelp": ("@ownline+1=00", None, None),
    # the Blitz page's locked rows say nothing again (the v0.62 audit's blank
    # help window): the row's line is read as $ff, the empty line
    "blitzhelp": ("@blitzlock=a9ffeaea", None, None),
    "swdicon": ("Ot6MenuTechIcon=6b", None, None),
    # Strago's page: an unset slot priced as a Lore; every Lore's line the first's
    "swdone": ("Ot6LoadoutHelpLine@one=80", None, None),
    # one skill in two rows: the held test gone
    "pickswd": ("@swdheld=eaeaea18", None, None),
    "pickrage": ("@rageheld=eaeaea18", None, None),
    "picklore": ("@loreheld=eaeaea18", None, None),
    # Strago's page without Aqua Rake's fixed row (the v0.63 WoB audit)
    "lorefree": ("@freerow=80", None, None),
    "loreprice": ("@unset=a901", None, None),
    "lorehelp": ("@lorehelp=a90a", None, None),
    "swddrawn": ("Ot6LoadoutMoved+3=a900", None, None),
    # #589, the lists' words (battle_listwords): a gil row keeps its MP price,
    # 0; it names one toss's price whatever the boost; a fifth digit has no
    # cell; CELES's ultimate reads "Break" again
    "gilmp": ("@gilmark=a900ea", None, None),
    "gilone": ("Ot6CoinTotal..Ot6PurseHolds/bd9d3e=a900ea", None, None),
    "gilwide": ("Ot6GilLine..Ot6NeedLine/c91027=c9ffff", None, None),
    "breakname": ("Ot6RuneName+210=ffffffffffff", None, None),
    # the help window after another page under Skills (menu_pagehelp): its map
    # left as that page left it
    "pagehelp": ("Ot6PageLeft=eaeaea", None, None),
    "dancehue": ("Ot6DancePageList=eaeaeaea", None, None),
    "pageface": ("Ot6LoadoutHead+15=eaeaea", None, None),
    # #589, L+R runs (battle_runboost): both landing on one read act as a pair;
    # both held as a window opens count as a press; a pair is never a run; a run
    # after 5 frames; any first press is the pair's; target select keeps the
    # pair; the nmi does not end a pair at its let-go
    "runraise": ("@lrboth=eaea", None, None),
    "runopen": ("@lropen=80", None, None),
    "runkeep": ("@lrtime+1=ff @lrtime+8=ff", None, None),
    "runsoon": ("@lrtime+1=04 @lrtime+8=04", None, None),
    "runfar": ("@lrjoin+1=ff", None, None),
    "runstale": ("@lrexit=eaeaea", None, None),
    "runreel": ("@lrreel=eaeaea", None, None),      # the reels keep the pair
    "rununseen": ("@lrgone=eaeaea @lrone=eaeaea @lrnone=eaeaea", None, None),
    # the pad read whole (battle_padread): no wait for the console's shift; one
    # that began under the read is not looked for; the wait has no end (its count
    # never falls)
    "padwait": ("@padwait=80 @padagain=80", None, None),
    "padagain": ("@padagain=80", None, None),
    "padbound": ("Ot6CtrlRead1..@padlook/3a=ea", None, None),
    # a tap between two of the battle loop's passes (battle_lrtap): no press is
    # kept for the loop; only one is; a committed action's counts; the pause is
    # not asked; a press still waiting as a row is picked moves the boost; one from
    # the command window is priced by the row of the list that opened since; that
    # list keeps the rows it drew before the press was taken
    "lrlatch": ("@lrlatch=eaeaea", None, None),
    "lrsingle": ("@lrroom+1=01", None, None),
    "lrlate": ("@lrlate=eaea", None, None),
    "lrpause": ("@lrpause=eaea", None, None),
    "lrpick": ("@lrpick=18", None, None),
    "lrparty": ("@lrparty=1860", None, None),   # a row aimed at the party is picked only at $38
    "lrrest": ("@lrrest=eaea", None, None),     # rows not yet drawn as A picks one never are
    "lrcmd": ("@lrcmd=eaea", None, None),
    "lrstage": ("@lrstage=eaea", None, None),
    # v0.65 abilities: a boost raised for Control, Leap, Row, Def. or Possess
    # is charged (Ot6CmdNoBoost an rtl: battle_control, battle_leap)
    "cmdnoboost": ("Ot6CmdNoBoost=6b", None, None),
    # v0.65 abilities: a rage's possessed turns roll vanilla's coin whatever
    # the tier (Ot6RageCoin an rtl: battle_ragetiers)
    "ragecoin": ("Ot6RageCoin=6b", None, None),
    # v0.65 abilities (battle_swdtech): a SwdTech multiplied by the points
    # that bought it (Ot6BoostDmg's `cmp #$07` gate made `cmp #$fe`); a
    # SwdTech charged as a Blitz is, x2.5 a point (@swdtech's jsl to
    # Ot6BlitzPrice)
    "swdmult": ("Ot6BoostDmg+25=fe", None, None),
    # v0.65 abilities (battle_dances): RandDance reads the next dance's row
    # (`lda f:DanceProp,x` made `DanceProp+4`)
    "dancestep": ("RandDance+45=84", None, None),
    # v0.65 abilities (battle_relics): the Gold Hairpin's (cost + 1) / 2 gone,
    # its wearer charged the table cost whole
    "hairhalf": ("Ot6SpellMP..Ot6MagicPrice/681a4a6b=68eaea6b", None, None),
    # v0.65 abilities (battle_mpcrit): the MP critical's 12 made 13
    "mpcrit": ("AttackerEffect_07+1=0d", None, None),
    # v0.65 abilities (battle_lockewor): a 1-point Steal's +40 made +41
    "stealtier": ("Ot6StealBoostLevel@b1+1=29", None, None),
    # v0.65 abilities (battle_lores): Ot6BoostPriceFor's x5 made x3 (every
    # boosted price, 1.5x a point instead of 2.5x)
    "lorex3": ("Ot6BoostPriceFor@x5+3=ea", None, None),
    # v0.65 abilities (battle_spells): a reach spell priced once, whatever its
    # points (Ot6PerPointPrice's add a point made nops)
    "reachprice": ("Ot6PerPointPrice@add+4=eaea", None, None),
    # v0.65 abilities (battle_offering): a boosted Fight's swings never added
    # (Ot6FightBoost an rtl)
    "offerboost": ("Ot6FightBoost=6b", None, None),
    # v0.65 abilities (battle_gembox): X Magic's second cast unpriced
    # (GetMPCost's `cmp #$17` made `cmp #$16`)
    "gemone": ("GetMPCost+25=16", None, None),
    "swdprice": ("Ot6AbilityCost@swdtech+5={Ot6BlitzPrice}", None, None),
    # v0.65 ability fixes: Retort's riposte priced as the stance again
    # (Ot6RiposteFree an rtl: battle_swdtech, battle_retort); any SwdTech
    # queued in the stance free, the first cut's rule (@swdtech: pla / lda
    # $3e4c,x / lsr / lda #0 / bcs / lda $3a7b / jsl Ot6CostFor / plp / rtl,
    # over the Tools arm after it, which battle_retort never takes);
    # a number the attack throws away multiplied again (Ot6CalcDiscarded
    # answers "kept", `clc / rtl`: battle_lores); Haste2 and Slow 2 on the one
    # body the head aimed at (Ot6TierSpread an rtl: battle_spells)
    "ripostecost": ("Ot6RiposteFree=6b", None, None),
    "stancefree": ("Ot6AbilityCost@swdtech=68bd4c3e4aa900b007ad7b3a22{Ot6CostFor}f0286b", None, None),
    "calckept": ("Ot6CalcDiscarded=186b", None, None),
    "tierone": ("Ot6TierSpread=6b", None, None),
    # Haste2 left out of the spread (WholeSide's $27 made $ff: battle_gogomimic's
    # boosted copy of Haste, its Ultima untouched); a Mimic's targets
    # widened whether it folded or not (Ot6MimicFold's last two `beq @keep`
    # made nops, WholeSide always yes: battle_gogomimic); and Ultima left
    # out of the spread (WholeSide's $14 made $ff: battle_ultimafold,
    # battle_gogomimic)
    "tiermimic": ("WholeSide+1=ff", None, None),
    "mimicspread": ("Ot6MimicFold+28=eaea Ot6MimicFold+40=eaea WholeSide=3860", None, None),
    "ultimaone": ("WholeSide+9=ff", None, None),
    # a Mimic's folded Ultima multiplied by the boost that bought it
    # (Ot6MimicFold's jsl Ot6FoldMark made nops: battle_gogomimic); a mark left
    # by a fold that never ran kept (Ot6FoldUnmark an rtl: battle_ragnarok)
    "mimicmark": ("Ot6MimicFold+49=eaeaeaea", None, None),
    # an Ultima copied as Ultima unmarked, and its points not handed back, so
    # the boost multiplies it (Ot6MimicFold's `beq @mark` made `beq @keep`,
    # Ot6MimicNoBoost's $14 made $ff); its points alone not handed back
    # (battle_gogomimic)
    "mimicultima": ("Ot6MimicFold+41=0b Ot6MimicNoBoost+1=ff", None, None),
    "mimicback": ("Ot6MimicNoBoost+1=ff", None, None),
    "stalemark": ("Ot6FoldUnmark=6b", None, None),
    # #560: a Debilitator adds one weakness whatever the boost
    "mimicdebil": ("Ot6DebilSteps+13=a900ea", None, None),
    # #579: a list's re-draw on map lines 0-3, whatever it has scrolled
    "listring": ("Ot6RestageRing=eaeaea", None, None),
    # #588: the load's spear goes to the bag and stays in the hand too
    # (its golden edge, below the loop: the run passes, the check refuses it)
    "spearkeep": ("@takeoff=eaeaeaea", None, None),
    # #587: the off hand takes a boost's swings too (v0.56's rule): the sitting-
    # out load becomes a branch over its rtl
    "offhand": ("@offhand=8001", None, None),
    # #585: the row called Portrait again
    "oldportrait": ("Ot6PaintName+10=8fa8abadab9aa2adffff", None, None),
    # #586: a Painter row on an ally plays Sketch's canvas, whose subject is
    # then no monster
    "canvas": ("@allyrow=eaea", None, None),
    # the painter's effects on an ally (ot6_paintfx.asm): the sprite never takes
    # its own palette back; what the skill did shows at the script's end; the
    # second star waits for frame 120; the brush's tiles loaded over the star's
    "paintkeep": ("AnimCmd_80_3c", None, None),
    # a Painter row or a Bestow on an ally aimed by Sketch's and Steal's own
    # rules again (Ot6AllyTargets returns at once), and Bestow alone
    "repick": ("Ot6AllyTargets=6b", None, None),
    "bestowpick": ("@bestowaim=eaeaeaea", None, None),
    "paintlate": ("Ot6PaintLands", None, None),
    "paintlong": ("Ot6PaintStarB+4=78", None, None),
    "painttiles": ("Ot6PaintLoad..Ot6PaintThreads/a00028=a00026", None, None),
    # #580: a display that changes as the battle computes an action, not as it
    # lands: the Debilitator's weakness; a Filch's or a Bestow's points; the
    # arrow of Relm's gift; her Still Life's and Underpainting's green (each
    # the store that holds it back, OT6_WEAKLATE, _PIPLATE, _GIFTLATE,
    # _UNDERLATE and _STILLLATE)
    "landweak": ("@weaklate=eaeaea", None, None),
    "landpip": ("Ot6Filch..Ot6BestowAnyAlly/9dffee=eaeaea Ot6Bestow..Ot6Trickshot/99ffee=eaeaea", None, None),
    "landgift": ("Ot6GiftGive..Ot6GiftSpend/0c07ef=eaeaea", None, None),
    "landpaint": ("Ot6PaintApply..Ot6ElemBitTbl/0c09ef=eaeaea Ot6PaintApply..Ot6ElemBitTbl/0c0bef=eaeaea", None, None),
    # no signing: the junk save's first save is unsigned
    "nosign": ("Ot6SaveSign", "junk/v0.44-wor-cyan", "the saved block is signed"),
    # the signature alone counts as signed: version 0 is raised in place, and
    # its junk reserve kept
    "sigonly": ("VerCheck=eaeaeaeaeaea", "junk/v0.44-sig-ver0", "and the tail"),
    # #552 piece F: row 12 read without its version test (Ot6EsperLeoRow an
    # rts): the junk save's $FF row 12 loads as progress
    "leorowall": ("Ot6EsperLeoRow", "junk/v0.44-wor-cyan", "the live row 12 is no progress"),
    # no raise: a v0.50 save's first save keeps layout version 1
    "noraise": ("Raise=eaeaeaeaeaea", "v0.50/wor-cyan-v1", "with layout version 2"),
    # the page reserves zeroed for the slot loaded, not the slot saved into
    "srcpages": ("SlotAt=ad1f02", "junk/v0.44-wor-cyan", "saveas: slot 1's codex and esper page pads"),
    # no New Game clear (battle_newgameloadouts, below)
    "noclear": ("Ot6NewGameClear", None, None),
    # #566, the six-class codex migration (Ot6CodexSix).  Not run at all: a
    # v0.50 save's page stays a four-class page
    "nosix": ("Ot6CodexSix", "v0.50/wor-kt-plates-v1", "the slot's codex page is signed 'O9'"),
    # its table read gives nothing (`lda f:Ot6ClassSplitTbl,x` becomes
    # `lda #$00`): every revealed weakness is lost
    "sixdrop": ("SixRead=a900eaea", "v0.50/wor-kt-plates-v1",
                "the slot's revealed classes are the file's, migrated"),
    # its four-bit mask gone (`and #$ff`): the $FF fixture's high bits read
    # on into the next species' table bytes
    "sixfour": ("SixFour=29ff", "junk/v0.46-kolts-classff",
                "the slot's revealed classes are the file's, migrated"),
    # every load runs it, signed or not (the load's `jsr Ot6CodexEnsure`
    # becomes `jsr Ot6CodexSix`): the second load rewrites a six-class page
    "loadsix": ("LoadEnsure=20{Ot6CodexSix}", "v0.50/wor-kt-plates-v1",
                "load2: the four-to-six rewrite has run once"),
    # an unsigned page signed without its tables zeroed (the wipe's store
    # becomes four nops): a page with no magic keeps what it held
    "nowipe": ("FreshWipe=eaeaeaea", "junk/v0.50-kolts-unsigned",
               "the slot's revealed classes are the file's, migrated"),
    # the page signed O9 with its class bytes left as the four classes wrote
    # them (the loop jumped over): what the six-class ROM did before the
    # migration; and the seed's row mask gone (battle_sixcodex, below)
    "sixnoop": ("SixNext=4c{SixTail}", None, None),
    "nomask": ("SixMask=eaeaea", None, None),
    # #566, the six classes' negatives (below, and the six_classes check):
    # the Mithril Pike's class byte a sword's; katana drawing the sword's
    # glyph cell; a sword's reveal showing the daggers' line; GAU's own
    # body Dagger (Ot6WeaponClass's `lda #OT6_CLS_FANG`, #581)
    "sixpike": ("Ot6WeapClassTbl+29=01", None, None),
    "sixglyph": ("Ot6ClassGlyphTbl+4=d9", None, None),
    "sixmsg": ("Ot6ClassMsgTbl=46", None, None),
    "sixgau": ("Ot6WeaponClass..Ot6ItemClass/68faa904=68faa902", None, None),
    # #571 (the trial of Octopath's numbers, which the owner did not keep):
    # Spear and Dagger swapped in the one weakness order (the table bytes 13,
    # 9 written 9, 13); Scan's messages back in vanilla's bit order for
    # poison, wind and pearl (the one order's Wind, Pearl, Poison keys
    # rewritten Poison, Wind, Pearl); and the flush rewrite: every line's
    # lead-cell address (the fast path's dec) dropped, and the hoisted veil's
    # 16x16 test masked to nothing
    "octorder": ("Ot6WeakOrderTbl+1=090d", None, None),
    "scanorder": ("Ot6WeakOrderTbl+9=030405", None, None),
    "flushaddr": (" ".join(f"@flushaddr{k}=ea" for k in range(6)), None, None),
    "flushveil": ("@flushveil+7=0000", None, None),
    # #573, the opening's HUD on the screen: the scroll veil's two loads
    # dropped (lines ride an animation's bg3 scroll, A1); a numeral's line
    # test always "no line" (digits land on the gauge, A5); the edge clamp's
    # upper bound gone (a line runs past x=255, A6); an emptied party row's
    # blank word 0 (its pip stays in the band twin, A4)
    "hudscroll": ("@flushscroll=eaeaeaeaeaea", None, None),
    "numline": ("@numline=80 @numret+1=00", None, None),
    # v0.55 RC review: the mass-numeral path (a hit on five or more targets,
    # DrawDmgNumSprites) back to vanilla's y (lda $38 / sec / sbc $3c / sta
    # $38): those numerals land on the shield lines
    "masslift": ("@masslift=a53838e53c8538", None, None),
    "hudclamp": ("@clamp+1=ff @anchorfit=8014", None, None),
    # v0.56 Gold Bear: the v0.55 line placement -- the Gold Bear's seed ($48)
    # added to every sprite's row (@rowadd's round-up $07 -> $4f), the row
    # taken whatever it is (@rowfit's bcc a bra) and no clear row sought
    # (@clear's bcc two nops)
    "hudrows": ("@rowadd+1=4f @rowfit=80 Ot6RasterRows@clear=eaea @anchorfit=8014", None, None),
    # v0.56: a body with no gauge draws its weaknesses' cells again (the
    # naked Merchant's '?' in South Figaro; @nogaugeweak's bne a bra)
    "nogaugeweak": ("@nogaugeweak=80", None, None),
    # v0.56: the blade's sign synced on every main-loop tick, not as the
    # absorb lands (@seenedge's bcc two nops): the v0.55 timing
    "runeseen": ("@seenedge=eaea", None, None),
    # #582: a blade row's swing: dropped (Ot6BladeCmd's beq a bra: the refused
    # row's raised sword); taken on
    # a refused row too (the beq two nops); through FightAttack's count, so
    # the boost adds swings; without the element (Ot6RuneSwing notes
    # nothing); and no sign as the swing is drawn
    "bladenoswing": ("@bladego=80", None, None),
    "blademute": ("@bladego=eaea", None, None),
    "bladeboost": ("@bladeon=20{Ot6FightCount}", None, None),
    "bladenorune": ("Ot6RuneSwing", None, None),
    "bladesign": ("Ot6BladeSign=eaeaea", None, None),
    # #582: the names coloured with no sign put back (the Def. window's white
    # sign)
    "signwhite": ("Ot6NameSigns=eaeaeaea", None, None),
    # #589: Ice's sign the list's blue icon again; and no background has clouds
    # (@clouds' store made stz)
    "signblue": ("Ot6SignGlyphTbl+1=ec", None, None),
    "clouds": ("@clouds=9c", None, None),
    "pipgone": ("@pipgone+1=0000", None, None),
    # v0.57: a line's first row gone (@rowtop's bcs a bra, @trytop's bcc two
    # nops): the Speck's line over the message box
    "toprow": ("@rowtop=80 @trytop=eaea", None, None),
    # the Speck weak to Bolt and Water again (monster_prop.dat +25)
    "speckweak": ("MonsterProp+10457=84", None, None),
    # points raised for a lost turn kept (Ot6LostTurn returns at once), and
    # dropped inside the character's own action too (its bne two nops)
    "lostturn": ("Ot6LostTurn=6b", None, None),
    "lostbegun": ("@begun=eaea", None, None),
    # the field's two hdma loads of $2105 from w7e896f again: a tile mode
    # flipped mid-frame under lines still in the map
    "bgmode": ("_c2d12e+1=6f89 _c2d12e+4=6f89", None, None),
    # the fuse's mark drawn as the battle font's own "!", bare on its left
    "fuseplate": ("Ot6FuseTile=1c181c181c181c181c181c001c181c00", None, None),
    # a shield count's wanted tile written only when the cell holds another: an
    # older upload still held lands over the count's own
    "shieldwant": ("@shwant=ddc0edf00a9dc6ed", None, None),
    # the top box's opens with bg3 off again ($12): every line blinks; and the
    # name never hidden (@boxhide's beq a bra): it shows before its box
    "boxlayers": ("@boxopen+1=12 Ot6MsgBoxOpen+1=12", None, None),
    "boxhide": ("@boxhide=80", None, None),
    # a Condemned count's outline left in the glow's colour
    "condemnglow": ("@condemn+1=0000", None, None),
    # a body an Escape has faded out keeps its line until its bit goes
    # (@faded's beq a bra); and loses it as the fade starts (no colour lit)
    "fadeline": ("@faded=80", None, None),
    "fadesoon": ("@fadegate+1=01 @fadehalf+1=0000", None, None),
    # a line's place given up as its body goes, in mid-attack: every line's rows are
    # laid out again (@goneblank's beq a bra)
    "lineclose": ("@goneblank=80", None, None),
    # the painter's stars go by the frame, whether their palette is loaded or not
    # (@held's beq a bra)
    "starclock": ("Ot6EventAnimCmd@held=80", None, None),
    # a chosen command's arrows pulse until its window closes (the bcc a bra)
    "arrowcalm": ("@calmed=80", None, None),
    # no HUD tick while a command is chosen and not begun (the ring at $2bae and $32cc,
    # each with its like): the call goes through a test, in the room of mode 7's matrix writes (Ot6Mode7Body)
    "hudstops": ("UpdateCharText=22{Ot6Mode7Body}f0 "
                 "Ot6Mode7Body=afcc327e2fce327e2fd0327e2fd2327e2fae2b7e2fb62b7e2fbe2b7e2fc62b7ec9ffd0045c{Ot6BgHud_ext}f06b", None, None),
    # SETZER's Coin Toss at level x 31, its coins a Dagger's class, and the boost buying
    # no toss
    "coinrate": ("Ot6CoinPrice..Ot6RainPasses/a91e802b=a91f802b", None, None),
    "coinclass": ("Ot6CoinPrice..Ot6RainPasses/a9088fb8577e=a9028fb8577e", None, None),
    "cointhrows": ("Ot6SetzerEffect..Ot6CoinPrice/bd9d3e2903=bd9d3e2900", None, None),
    # the names' buffer keeps the boost cells of its last staging (the jsr, nops)
    "pipnames": ("@pipnames=eaeaea", None, None),
    # the count drawn one high (DrawCondemnNum's `dec` a nop): a digit's shape
    # that is not the count's
    "condemnhigh": ("DrawCondemnNum+6=ea", None, None),
    # v0.58: what the battle NMI's hooks hand back (M.nmiReturnWatch): the HUD
    # flush's B not cleared, and the side window's price line's (its `tdc` a nop)
    "highzero": ("@highzero=ea", None, None),
    "needhigh": ("Ot6NeedLine..Ot6SetzerConfirm/7be2206b=eae2206b", None, None),
    # battle_thief: a Filch's chip pays its point no one; a Filch banks past the cap; and so does a turn's regen
    "filch0": ("Ot6Filch..Ot6BestowAnyAlly/1a9d9c3ea901=ea9d9c3ea901", None, None),
    "filchcap": ("Ot6Filch..Ot6BestowAnyAlly/c905b0=c906b0", None, None),
    "regencap": ("Ot6ActionEnd..Ot6BpBegin/c905b0171a9d9c3e=c90ab0171a9d9c3e", None, None),
    # Ot6ActionEnd's charge computed and not stored: the bank stays as it was (battle_retaliate_script's "bank" rule;
    # v0.59, a charge written after a frame's start was read as this)
    "nocharge": ("Ot6ActionEnd..Ot6BpBegin/b002a9009d9c3e=b002a900eaeaea", None, None),
    # #583: every shield line rebuilt and placed on every tick again (the
    # key's first test, @linekey's bne, a bra; @placekey's beq two nops)
    "linerebuild": ("@linekey=80 @placekey=eaea", None, None),
    # #572: every weakness its cell.  A line stops at four again; a wide line
    # that ends leaves its tail in the map (@widetail's beq a bra); one at the
    # right edge is held as if it had six cells (@wideclamp's bcs a bra, and
    # the commit's range test jumped over); an absorbed element gets a cell
    # (both `eor #$ff` made `lda #$ff`: nothing absorbed); a line that grew
    # waits for the script's end (@grow's bne a bra); and a veiled line's fill
    # written on every nmi again (@veilonce's beq a bra)
    "fourcells": ("@weakcap+1=08", None, None),
    "widetail": ("@widetail=80", None, None),
    "wideclamp": ("@wideclamp=80 @anchorfit=8014", None, None),
    "absorbcell": ("@absorbkey=a9ff @absorbset=a9ff", None, None),
    "widegrow": ("Ot6BgHud_ext@grow=80", None, None),
    "veilonce": ("@veilonce=80", None, None),
    # #572: a numeral's lift takes every line for six cells (@numwide's bne two
    # nops)
    "numwide": ("@numwide=eaea", None, None),
    # #590: the battlefield never divided: every line hidden for an effect's
    # length again (Ot6RasterVeil's first test always true)
    "rasteroff": ("@rasteron=a9ff00", None, None),
    # #590: no bg3 picture is seen to reach a line's row (the store made stz):
    # the line cuts through it; black bg3 taken for clear whatever bg1 has
    # under it (the beq a bra); the lines' map on rows 16 on of $7c00, the
    # R-Hand/L-Hand window's (its scroll, its clear and its copy); and a line
    # copied there at the width the builder wants, not the one it was placed
    # with (`lda OT6_WIDE,x` made `lda OT6_LINEW,y`)
    "rastercut": ("@rowsdrawn=9c", None, None),
    "rasterblack": ("@bg1+3=80", None, None),
    "rasterhand": ("@maprow1+1=7f @maprow2+2=7e @maprow3+1=10", None, None),
    # (and only shown from row 18 on, the hands' names: they stand on the field)
    "rasternames": ("@maprow1+1=8f", None, None),
    "rasterwide": ("@copywide=b988ef", None, None),
    # v0.59: a drawn line placed again while a damage numeral is up (the
    # numerals' test in Ot6BgHudTick @quiet masked to nothing)
    "numhold": ("@numhold+1=00", None, None),
    # v0.65: a numeral whose body has no line left at vanilla's place (@numret's
    # bra falls to the way out).  The mutants of the lift's other tests
    # (numline, stacklift, numswap, numshut) carry it too: alone, each would
    # leave its numeral to this rule, which rests it above the same row
    "numreturn": ("@numret+1=00", None, None),
    # v0.65: a numeral's lift that looks where its digits stand, shaken with the
    # monster (@numsway's bcs a bra, the shake's margin off both edges): v0.64's
    "numsway": ("@numsway=80 @numswayr+1=1f01 @numswayl+1=0001", None, None),
    # #593: a held line keeps its old place after its body moved to another
    # row, as up to v0.61 (@rowmoved's beq a bra)
    "numshift": ("@rowmoved=80", None, None),
    # #593: bodies of one kind on one spot share a line (Ot6StackHide): the line
    # of the body drawn last, behind, not in front (the draw order walked from
    # its end); the target cursor's state never matched; a gone body's line on
    # the stack's place left standing when the next one's line comes up while a
    # script runs (@gonedead's bne a bra)
    "stackback": ("@ordstart+1=24 @ordstep=cacacaca", None, None),
    "stackaim": ("@aimstate+1=ff", None, None),
    "stackdead": ("@gonedead=80", None, None),
    # and a stacked body's numeral not lifted over the stack's line (the
    # lift's stack test a bra: vanilla's place, on the line's cells)
    "stacklift": ("@numstack=80 @numret+1=00", None, None),
    # the review of the stacked line: the lines held for an attack's raster
    # whatever the target cursor did (v0.62's first cut: @rtaimheld's beq a
    # bra), and the body in front chosen among bodies under Vanish too
    # (@skvisible's beq a bra)
    "stackrthold": ("@rtaimheld=80", None, None),
    "stackvanish": ("@skvisible=80", None, None),
    # v0.65: the numeral's lift not told which body a stack's line is being
    # handed to (@numswap's ora reads OT6_STACKHIDE again: v0.64's lift)
    "numswap": ("@numswap+1=54 @numret+1=00", None, None),
    # and a stacked numeral left at vanilla's place while no line of the stack
    # stands (@numown's bra falls through to the way out)
    "numgone": ("@numown+1=00", None, None),
    # and the lift not told of a body whose own line was just closed for
    # another's of its stack (@numgoing's ora reads SK_NEW again)
    "numshut": ("@numgoing+1=b5 @numret+1=00", None, None),
    # the lines' rows keep the effect's bg3 colour math (each `and #$fb` of
    # Ot6RasterMath an `and #$ff`)
    "rastertint": ("Ot6RasterMath..Ot6RasterRows/29fb=29ff", None, None),
    # and rows the effect has never get line 0's value back (@give's eight
    # stores made loads)
    "nogive": ("Ot6RasterMath..Ot6RasterRows/d0039d=d003bd", None, None),
    # line 39 given line 0's value like any other (the guard's bne a bra)
    "line39": ("Ot6RasterMath..Ot6RasterRows/e0318ad0=e0318a80", None, None),
    # a row given back to its line on every picture that leaves it clear (and the
    # battlefield kept divided for it); and some sixty scanlines of main loop
    # spent at every picture, as scanning it took (`ldx #$0800`, `dex`, `bne`,
    # the load the jsr replaced and `rts`, in mode 7's place)
    "rasterblink": ("@sticky=20{Ot6RasterShow}eaea @allgone+1=00", None, None),
    "rasterslow": ("Ot6Bg3Frame_ext@slow=20{Ot6Mode7Body} Ot6Mode7Body=a20008cad0fdadc96260", None, None),
    # the boost cells of the list an ally is chosen from: not painted by the flush
    # (its third map the second again); as old as the names in the map sent to it
    "pipthird": ("@pipthird+1=fffd", None, None),
    # (v0.60: and the names' own buffer, which that map is made from, as old too)
    "pipallies": ("Ot6PipAllies=60 @pipnames=eaeaea", None, None),
    # Short's Def. box taken for Window's, which is beside the names (the beq a bra)
    "pipdef": ("@defshort=80", None, None),
    # points raised and not used when the fight is decided: kept at every ending
    # (Ot6FightOver an rtl); kept when a scene that ends it begins (no event in the
    # list: its load made `lda #$ff`); by who has run (Ot6RanAway's jsl in Cmd_2a
    # made nops); and dropped by every scene (the beq a bra)
    "fightover": ("Ot6FightOver=6b", None, None),
    "scenenone": ("@sceneid=a9ff", None, None),
    "ranaway": ("@ranaway=eaeaeaea", None, None),
    "sceneall": ("@scenetest=80", None, None),
    # raised points shown with no enemy left standing (the bne a bra); and R taken
    # after the fight was called over (the bmi, nops)
    "nofoe": ("@nofoe=80", None, None),
    # #593: a script under way that brings an enemy back does not show what was
    # raised (Ot6FoeComing's bne, nops)
    "wavebusy": ("@coming=eaea", None, None),
    # ... the tick between scripts never asks (Ot6NoFoeSet's bne, nops); and the
    # signal without its $3A95 term (Ot6FoeOnWay's ora, nops: the review's noora)
    "wavehide": ("@wave=eaea", None, None),
    "noora": ("Ot6FoeOnWay+8=eaeaea", None, None),
    # battle_airforce: a break inside a lit fuse cancels nothing (named in the
    # suite's header since wt/v052-tg-wob3, wired by wt/v061-sweep); and
    # battle_shadowpin_immune: the Ghost Train blocks neither Slow nor Stop
    # (its MonsterProp +22, blocked status 3, zeroed)
    "fuse_never": ("Ot6FuseCancel+3=80", None, None),
    # #593, battle_atmaweapon: the cancel keeps monster switches 0 and 1
    # (Ot6FuseTbl's AtmaWeapon row, +5 the switches it keeps, $fc a $ff), and
    # in the last phase switch 2 (its low row's, $fb a $ff)
    "fuse_no_trigger": ("@atmahigh+5=ff", None, None),
    "atma_low_keeps": ("@atmalow+5=ff", None, None),
    # battle_airforce's other rules (v0.62, build/attempts/wt/v062-driver/
    # airforce/), the MissileBay's script (AIScript::_327, from its fuse
    # label up to the next boss's): the rotation's Missile above the gate a
    # Launcher; the gate at 3,584 HP; that Missile Shrapnel ($D7); the arming
    # turn's Missile Shrapnel; its death counter fires the Launcher for its
    # Smoke.  Its line reads "Missiles lack on!".  Its Ot6FuseTbl row names
    # $0148, or keeps monster switch 0 ($FF for $FE).  Ot6FuseCancel snuffs an
    # unlit fuse (its bcc gone); any break snuffs every lit fuse on the field
    # (its first load a jsr to a loop over the monsters, written over the title
    # splash's Ot6EraseSplashVersion, which no battle runs: bank $F0 has five
    # bytes free); Ot6FusePoll reads a dead or absent body's fuse
    "bayonce": ("Ot6FuseMissileBay..Ot6FuseChadarnook/feddff=fecdff", None, None),
    "baygate": ("Ot6FuseMissileBay..Ot6FuseChadarnook/fc06360c=fc06361c", None, None),
    "bayhigh": ("Ot6FuseMissileBay..Ot6FuseChadarnook/feddff=fed7ff", None, None),
    "bayarm": ("Ot6FuseMissileBay..Ot6FuseChadarnook/f147ddf9012400=f147d7f9012400", None, None),
    "baydeath": ("Ot6FuseMissileBay..Ot6FuseChadarnook/fc120000f5010110ff=fc120000f147cdfeff", None, None),
    "bayline": ("MonsterDlg..MonsterName/8ca2acaca2a59eacffa5a89ca4=8ca2acaca2a59eacffa59a9ca4", None, None),
    "bayrow": ("Ot6FuseTbl..Ot6FuseLineTbl/4701c83301feff00=4801c83301feff00", None, None),
    "baykeep": ("Ot6FuseTbl..Ot6FuseLineTbl/4701c83301feff00=4701c83301ffff00", None, None),
    "snuffunlit": ("Ot6FuseCancel+12=eaea", None, None),
    "bodysnuff": ("Ot6FuseCancel=20{Ot6EraseSplashVersion} Ot6EraseSplashVersion=08c2105adaa00800b93eed100820{Ot6FuseLit}"
                  "900320{Ot6FuseSnuff}c8c8c0140090ecfa7a28b93eed60", None, None),
    "deadlit": ("Ot6FusePoll+42=eaea Ot6FusePoll+49=eaea", None, None),
    "immunelift": ("MonsterProp+8406=00", None, None),
    # #593: a Mug that fells an arm of Inferno: no steal line queued before the
    # arm's (Ot6ArmFell's bcs a bra)
    "stealmsg": ("@stealmsg=80", None, None),
    # #593: Ice's battle colour back to vanilla's dark blue (BattleFontPal's
    # palette 3, colour 3)
    "icedark": ("BattleFontPal+30=007c", None, None),
    "overraise": ("@overdeny=eaea", None, None),
    # a line goes by $201e alone, which an enemy's escape leaves set (the and, nops)
    # (the fade's own test, v0.60, off too: @faded's beq a bra)
    "fledline": ("@bodies=eaeaea @faded=80", None, None),
    # a line stays while its body is thrown off its place (the beq a bra)
    "awayline": ("@away=80", None, None),
    # a standing enemy's line is gone for the length of every script
    "scriptline": ("@unmoved=eaea @moved=38eaea", None, None),
    # wind's icon back in cell $ef, which the fill draws in 16x16 tiles
    "windcell": ("Ot6ElemGlyphTbl+4=ef", None, None),
    # #583: the halo's budget counted whole on every frame again (the step's
    # three groups of sprites made 33, past the last)
    "halowhole": ("h_haloStep+1=21", None, None),
    # the halo and the damage numerals: no numeral noted, so each is counted like
    # any sprite where the count happens to see it (v0.59's; the stx, nops); one
    # taken to rest at the row it is on this frame (OT6_NUMROWS is $ede5 + 20; in
    # mode 7's place); a count gone on with past a sprite that has gone (the bcc,
    # nops); and no copies of the head at all
    "halonum": ("@numnote=eaeaea", None, None),
    "halobob": ("@numrest=20{Ot6Mode7Body}eaea Ot6Mode7Body=a53838e53c9df9ed60", None, None),
    "halorun": ("h_haloRun=eaea", None, None),
    "halogone": ("h_haloGone=a900ea", None, None),
    # STRAGO's study: none; at any boost (the compare with 3 made 0); and Scan at a
    # party member keeping the price its boost had (@scan's `bne @keep` a bra)
    "studyoff": ("Ot6StudyOne=60", None, None),
    "studyany": ("Ot6StudyOne+10=00", None, None),
    "studyprice": ("Ot6QueueFold..Ot6MimicFold/d0f2ad7b3a=80f2ad7b3a", None, None),
    # #573 r2: the edge clamp's lower bound gone (a line at the left edge
    # anchored in column 0 or 1, its emblem under the masked left 8 px)
    "hudclampmin": ("@clampmin=80 @anchorfit=8014", None, None),
    # (each of the three placement mutants above also jumps over the
    # commit's range test, @anchorfit's bra: v0.56's review made the builder
    # refuse an anchor off the field, which would hide their bad lines)
    # v0.56 review: the numeral lift's scratch back on the hud builder's
    # stage (its four words' addresses, OT6_NUMLIFT+0..+6 = $7EEE09..,
    # rewritten OT6_HUDSTAGE+0..+6 = $7EEFA4.., in Ot6NumLift_ext up to
    # @liftend): the lift, inside the NMI, writes the main loop's scratch
    "numscratch": ("Ot6NumLift_ext..@liftend/09ee7e=a4ef7e Ot6NumLift_ext..@liftend/0bee7e=a6ef7e "
                   "Ot6NumLift_ext..@liftend/0dee7e=a8ef7e Ot6NumLift_ext..@liftend/0fee7e=aaef7e", None, None),
    # #573 point 1: the kit window's row without its four leading blanks
    # (Ot6KitRowFrame's `lda #$04 / sta $5756` made 1): every name starts in
    # column 1, under the cursor (Lore's rows start in column 3)
    "kitgap": ("Ot6KitRowFrame+16=01", None, None),
    # #573 point 1: the side window's price never set (Ot6KitNeeded returns
    # at once, an rtl): "MP Needed" keeps whatever the last list left there
    "kitneeded": ("Ot6KitNeeded=6b", None, None),
    # #573 round three: the side window's price set only when a row is drawn,
    # never on a cursor move (Ot6KitScrollBar's `jsl Ot6KitNeeded` made four
    # nops): "MP Needed" trails the cursor until the next draw
    "kitlag": ("Ot6KitScrollBar=eaeaeaea", None, None),
    # v0.55 review: the flush never uploads a slot's shield-count tile (its
    # pending load made `lda #$00`): a recovered gauge keeps the old count's
    # tile (battle_stormdrgn's 60 drawn frames)
    "noupload": ("@shpend=a900eaea", None, None),
    # #573 round three, the Dance list in Lore's look: the side window's
    # price never set for a dance (Ot6DanceNeedSet returns at once, an rts),
    # and each row's three leading blanks made one (Ot6DanceRowBuild's
    # `lda #$03` operand): the names in the cursor's columns
    "danceneeded": ("Ot6DanceNeedSet=60", None, None),
    "dancegap": ("Ot6DanceRowBuild+20=01", None, None),
    # v0.55 RC review: R in the Dance list priced vanilla's two-column cell
    # (row * 2 + scroll: `lda $893b,y / asl / adc $8937,y`) instead of the
    # entry (scroll + row): a scrolled cursor prices an empty cell or another
    "danceraise": ("@raisedance=b93b890a793789", None, None),
    # v0.55 RC review: Ot6ThiefClamp moves the cursor but not the scroll
    # (the pull-back's store made three nops): a list that shrank under a
    # scrolled window opens past its end, a blank row in it
    "thiefscroll": ("@clampscroll=eaeaea", None, None),
    # v0.55 review: Dadaluma's knife fan (the fuse's arm) on another count of
    # spells: his `if_battle_var_greater 2, 2` (FC 0D 02 02, 86 bytes past
    # Ot6FuseDadaluma) made 2, 3 (three spells) and 2, 1 (one)
    "dada3": ("Ot6FuseDadaluma+86=fc0d0203", None, None),
    "dada1": ("Ot6FuseDadaluma+86=fc0d0201", None, None),
    # #573 round three: a monster line's cells blanked in place again at the
    # rebuild's start (the six stores into OT6_HUDSTAGE pointed back at the
    # shadow line and the lead cell), so a flush that lands inside the
    # rebuild paints the line blank while the others show
    # (#583: a line is rebuilt only when it changes, so the mutant also
    # rebuilds every line on every tick, or a flush seldom lands inside one)
    "hudstage": ("@hudstage=9ff5ec7e @hudstage+4=9ff7ec7e @hudstage+8=9ff9ec7e "
                 "@hudstage+12=9ffbec7e @hudstage+16=9ffdec7e @hudstage+20=992ceeea "
                 "@linekey=80 @placekey=eaea", None, None),
    # #573 point 3: a body with no gauge (Terra's flashback soldiers) draws a
    # gauge (the shieldless test's `and #$3f` made `ora #$01`: count 1), and
    # the Stop mark staged for a gaugeless body again (Ot6MarkStage's
    # shieldless branch two nops, #546's flash_mark)
    "nogaugelead": ("Ot6BgHudLine@nogauge=0901", None, None),
    "nogaugemark": ("Ot6MarkStage+18=eaea", None, None),
    # the damage rule (DESIGN.md "Shielded resistance"), each red at its own
    # rule in battle_charweak / battle_laterhits: nobody's weakness doubled
    # (Ot6RuneWeakMul an rtl); no shielded halving (Ot6ShieldedMulW $10, the
    # identity); the breaking hit doubled (Ot6BrokenDmg's mark test `and
    # OT6_HITBRK` made `and #$00`, nop); no Broken x2 (its asl/rol four nops)
    "weakoff": ("Ot6RuneWeakMul=6b", None, None),
    "halfoff": ("Ot6ShieldedMulW=10", None, None),
    "brk2x": ("Ot6BrokenDmg+8=2900ea", None, None),
    "nobrk": ("Ot6BrokenDmg+23=eaeaeaea", None, None),
    # #569: the Tentacles' claims and holds.  A claim looks at no other body (the
    # loop's `ldx #$08` made #$12, the last slot); a fuse outlives its member
    # (Ot6SeizeFell's "no claim" branch taken always; Ot6SeatHoldable blind to
    # the member's status and standing); a break frees no one (the sixteen rows'
    # RELEASE flags off)
    "tentshare": ("Ot6SeizeCond+22=12", None, None),
    "tentfell": ("Ot6SeizeFell+5=80", None, None),
    "tenthold": ("Ot6SeatHoldable+22=00 Ot6SeatHoldable+31=eaea", None, None),
    "tentrelease": ("Ot6FuseTbl..Ot6FuseLineTbl/01f0ff40=01f0ff00", None, None),
    # the battle loads a character's maximum MP as the current one (LoadCharProp's
    # lda $160d,y made $160f)
    "fullmp": ("LoadCharProp+13=0f", None, None),
    # #569: the name box with the menu slid reads table $11 unsplit; its close
    # keeps the centring offset
    "boxslid": ("Ot6Hdma2Pick_ext+25=eaea", None, None),
    "boxkeep": ("Ot6NameBoxClose_ext+13=80", None, None),
    # #569: the Ice Dragon's four arming blocks ask `if_status_clr` (AI condition
    # $09) of their seats, not `if_status_set` ($08)
    "icearm": ("Ot6FuseIceDragon+11=09 Ot6FuseIceDragon+28=09 Ot6FuseIceDragon+45=09 Ot6FuseIceDragon+62=09",
               None, None),
    # v0.59, B goes on with a text box (ot6_dlgkey.asm): the field's edge is
    # B held (`eor #$ff` made `lda #$ff`); a page with a choice takes B (the
    # branch over the clear made `bra`); the battle's B is the raw pad's held
    # B ($0b) for the new presses ($09)
    "dlgbheld": ("@dlgbedge=a9ff", None, None),
    "dlgbchoice": ("@dlgbchoice=80", None, None),
    "dlgbbheld": ("@dlgbnew+1=0b", None, None),
    # the chocobo ride out of Figaro: one of its three waits back to vanilla's
    # `loop 255 / wait 1 / loop_until $01B4` (A down) from `wait_dlg`
    "ridewait1": ("Ot6RideWait1=b0ffb401bcb401", None, None),
    "ridewait2": ("Ot6RideWait2=b0ffb401bcb401", None, None),
    "ridewait3": ("Ot6RideWait3=b0ffb401bcb401", None, None),
    # the Blue Dragon (battle_bluedrgn, AIScript::_338: its bytes run from
    # Ot6FuseDirt's block up to Ot6FuseBlue, the fuse's resume point; each
    # pattern is found there once, but f9022402 in all five Rippler blocks;
    # mutant_rom.py prints the count).  It arms with nobody Hasted
    # (`if_status_set ALL_CHARS, HASTE` asked `if_status_clr`); it casts Scan
    # on itself for Slow
    "bluearm": ("Ot6FuseDirt..Ot6FuseBlue/fc084313fc093613=fc094313fc093613", None, None),
    "blueslow": ("Ot6FuseDirt..Ot6FuseBlue/f13619fd=f13618fd", None, None),
    # ... its line (battle dialogue $A9) reads "eyes your Waste"
    "blueline": ("MonsterDlg..MonsterName/9eb29eacffb2a8aeabff879aacad9e=9eb29eacffb2a8aeabff969aacad9e", None, None),
    # ... its four Hasted-seat blocks aim Rippler at itself (SELF, $36);
    # the nobody-Hasted block casts CleanSweep for Rippler; the five Rippler
    # blocks clear monster switch 3 for 2, so the fuse's switch stands and
    # it casts again unannounced
    "blueself": ("Ot6FuseDirt..Ot6FuseBlue/f1489e=f1369e Ot6FuseDirt..Ot6FuseBlue/f1499e=f1369e "
                 "Ot6FuseDirt..Ot6FuseBlue/f14a9e=f1369e Ot6FuseDirt..Ot6FuseBlue/f14b9e=f1369e", None, None),
    "bluerand": ("Ot6FuseDirt..Ot6FuseBlue/f9022402f1449e=f9022402f1448d", None, None),
    "blueclear": ("Ot6FuseDirt..Ot6FuseBlue/f9022402=f9022403", None, None),
    # ... and its Ot6FuseTbl row ($0152): the row names another species
    # ($0151), so no fuse of its is lit; the cancel keeps monster switch 2
    # (mask $FF for $FB), or clears switch 1 with it ($F9)
    "bluerow": ("Ot6FuseTbl..Ot6FuseLineTbl/52019e3701fbff00=51019e3701fbff00", None, None),
    "bluekeep2": ("Ot6FuseTbl..Ot6FuseLineTbl/52019e3701fbff00=52019e3701ffff00", None, None),
    "bluekeep1": ("Ot6FuseTbl..Ot6FuseLineTbl/52019e3701fbff00=52019e3701f9ff00", None, None),
    # the v0.63 World of Balance audit's fixes, each mutant the fix taken back:
    "cleavemp": ("@cleavemp=38ea", None, None),        # Cleave on the 3-BP row whatever his max MP
    "setzerclamp": ("@setzerclamp=eaeaeaea @setzerkit+1=04", None, None),  # Setzer's table unclamped
    "runicbounce": ("@bounce+3=00", None, None),       # Runic's line without the bounce's
    "runepageopen": ("@pageopen=18", None, None),      # Celes's page shut (the Skills row grey)
    "ragelist": ("@ragecost=a900eaea", None, None),    # the Rage list's side window priced 0
    "summonbox": ("Ot6NeedDest+5=c9ff", None, None),   # the esper row's price under the summon window
    # v0.64, a break flash's white drawn in the sprite (battle_palpush): no
    # white phase drawn; the white drawn on every body with no flash pending
    # (its idle test a no-op, the phase test an `ora`)
    "palnowhite": ("Ot6MonObjPal+10=00", None, None),
    "palstuck": ("Ot6MonObjPal+4=00 Ot6MonObjPal+9=09", None, None),
    # and a pending tick ($ff, the damage frame still to come) drawn white: the
    # pending test gone
    "palpend": ("Ot6MonObjPal+5=eaeaeaea", None, None),
    # the v0.63 World of Ruin audit's fixes, each mutant the fix taken back:
    "chadclock": ("@counterclock=f80300", None, None),  # Chadarnook's counter's swap keeps his clock
    "stolentake": ("@stolentake=a90000a860", None, None),  # the stolen gil read as 0: scaled with the rest
    "anyrow": ("@anyrow=c9ff", None, None),            # an any-weapon row's hit names its one type
    "nogauge": ("Ot6ElemMsg_ext@nogauge=8003", None, None),
    # #596: a body with no gauge sets $3401 to "none" again (dec a: $ff, the
    # loop's stop and the line; the bit skips @say's lda #$15 into its store)
    "nobanner": ("Ot6ElemMsg_ext@nogauge=3a8304ea2c", None, None),
    # #595: a boost the fight's end takes back leaves an open list as it was
    "listredraw": ("Ot6FightOverAll_ext@kept=80", None, None),
    # v0.65 systems coverage: Config's Cursor (battle_cursormemory): the command window's open clears the cursor
    # block whatever the Config says (Reset's arm); Down at a kit list's last entry scrolls on past it (and, since
    # v0.65's store keeps every kit's cursor on a listed row, the store's clamp off for every kit, or it would pull
    # the scroll back unseen while the window shows the blank row: @kitmode's cmp #$08 lets no kit through)
    "memreset": ("UpdateMenuState_04+7=00", None, None),
    "kitend": ("Ot6KitScrollDown+6=eaeaeaea @kitmode+1=08", None, None),
    # wt/v065-cursor: the cursor's store clamps Tools, Blitz and SwdTech no more (v0.64's rule: Down walks a short
    # list's cursor onto its empty rows)
    "kitshort": ("@kitmode+1=03", None, None),
    # wt/v065-cursor: the kit window's open clamps the shared cursor no more (v0.64's Tools, Blitz and SwdTech:
    # GOGO's Tools opened on his Steal list's cursor, scrolled past its end)
    "kitcross": ("Ot6KitOpenClamp@openclamp=eaeaeaea", None, None),
    # selling (shop_sell): the sell price not halved (_c3bb65's lsr); the total drawn two cells left
    "sellfull": ("_c3bb65+20=ea", None, None),
    "selltotal": ("_c3bbd7+4=9d", None, None),
    # Reequip Empty (field_reequip): menu state $6E's EquipRemoveAll skipped
    "noempty": ("MenuState_6e+3=eaeaea", None, None),
    # Controller Multiple (battle_multipad): the battle reads controller 1 whatever the Config says
    "multisingle": ("UpdateCtrlBattle+3=80", None, None),
    # wt/v065-cursor: OT6's L and R read both pads again ($0A, z04: pad 1 | pad 2), v0.64's
    "lrforeign": ("Ot6LrFrames+1=0a", None, None),
    # the Colosseum (battle_colosseumbets): the prize read from the record's second byte
    "colprize": ("LoadColosseumProp+19=01", None, None),
    # the reload after a game over (battle_bossrematch): Ot6CodexLoaded returns at once
    "reloadcodex": ("Ot6CodexLoaded=6b", None, None),
    # coverage-v064 risks 1 and 2 (save_slots, codex_saveas, save_newcart):
    # a Continue of slot 2 copies slot 1's esper page live (Ot6EsperCopySlotToLive's
    # slot 2 loop reads $317000), and of slot 1 slot 2's; a save into slot 2
    # writes its esper counters over slot 1's page (Ot6EsperSaveAs's slot 2
    # loop); a Save As into slot 1 copies the codex tables into slot 2's page
    # (Ot6CodexSaveAs: every `sta f:$316010,x` a $316410); a load of slot 2
    # ensures page 1 (Ot6CodexLoaded's `ldx #$0400` a #$0000); and a New Game's
    # page signed without its tables zeroed (Ot6CodexNewGame's wipe store
    # four nops)
    "slot2load": ("Ot6EsperCopySlotToLive..Ot6EsperSaveAs/bf007431=bf007031", None, None),
    "slot1load": ("Ot6EsperCopySlotToLive..Ot6EsperSaveAs/bf007031=bf007431", None, None),
    "slot2save": ("Ot6EsperSaveAs..Ot6EsperEarn/9f007431=9f007031", None, None),
    "codex1": ("Ot6CodexSaveAs..Ot6SeedShields/9f106031=9f106431", None, None),
    "loadarm2": ("Ot6CodexLoaded..Ot6CodexSaveAs/a20004=a20000", None, None),
    "ngwipe": ("Ot6CodexNewGame..Ot6NewGameClear/9f106c31=eaeaeaea", None, None),
    # ctrl_poweron: Ot6PowerOnClear leaves $1D50-$1D54 as the console powered on
    "ctrlkeep": ("Ot6PowerOnClear..Ot6NewGameZero/9c501d9c511d9c521d9c531d9c541d=" + "ea" * 15, None, None),
    # coverage-v064's Hired Help arms: Interceptor never (Ot6ShadowFielded's
    # carry always clear); a pincer walked sideways (Ot6CoinAnim's arrangement
    # compare against 7, never true); SHADOW never hirable (the ghost)
    "hirenofield": ("Ot6ShadowFielded..Ot6CoinAnim/28fa3860=28fa1860", None, None),
    "hireside": ("Ot6CoinAnim..Ot6HireCoord/ad1f20c902=ad1f20c907", None, None),
    "hireghost": ("Ot6ShadowHirable..Ot6HirePoseSave/3860=1860", None, None),
}
for name, (edit, fx, want) in MUTANTS.items():
    w.edge([f"build/mutants/{name}.sfc"], "sh",
           implicit=["tools/build/mutant_rom.py", "build/ot6.sfc", "ff6/rom/ff6-en.dbg"],
           cmd=f"mkdir -p build/mutants && python3 tools/build/mutant_rom.py build/ot6.sfc "
               f"ff6/rom/ff6-en.dbg build/mutants/{name}.sfc "
               + " ".join(f"'{e}'" for e in edit.split()),
           desc=f"mutant ROM {name}")
    if fx is None:
        continue
    d = f"{GOLDEN_DIR}/{fx}"
    out = f"build/results/golden/mutant_{name}.ok"
    w.edge([out], "sh", implicit=golden_common + [f"build/mutants/{name}.sfc", f"{d}/manifest.json",
                                                  f"{d}/battery.sram"],
           cmd=f"OT6_ROM=build/mutants/{name}.sfc OT6_DBG=ff6/rom/ff6-en.dbg OT6_GOLDEN_TAG={name}_ "
               f"nice tools/build/run_golden_save.sh redrun {d} {out} \"{want}\"",
           desc=f"golden save {fx} on the mutant {name} (must go red)", pool="side")
    qual.append(out)
    golden_outs.append(out)
# #588: the Dragoon Boots' spears on spearkeep: LOCKE still holds his after the
# load, and the check must say so
w.edge(["build/results/golden/mutant_spearkeep.ok"], "sh",
       implicit=golden_common + ["build/mutants/spearkeep.sfc", f"{GOLDEN_DIR}/junk/v0.56-boots-spear/manifest.json",
                                 f"{GOLDEN_DIR}/junk/v0.56-boots-spear/battery.sram"],
       cmd="OT6_ROM=build/mutants/spearkeep.sfc OT6_DBG=ff6/rom/ff6-en.dbg OT6_GOLDEN_TAG=spearkeep_ "
           f"nice tools/build/run_golden_save.sh negative {GOLDEN_DIR}/junk/v0.56-boots-spear "
           "build/results/golden/mutant_spearkeep.ok LOCKE",
       desc="golden save junk/v0.56-boots-spear on the mutant spearkeep (must be refused)", pool="side")
qual.append("build/results/golden/mutant_spearkeep.ok")



# battle_newgameloadouts (#389): a New Game on an all-ones console, then the
# battle lists its loadout bytes build, on a battery seating GAU and one
# seating STRAGO; and on the mutant without Ot6NewGameClear, which must go
# red.
ng_common = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
             copy_if_changed_from(newgame_suite), "tools/build/run_tagged_suite.sh"] + \
    [copy_if_changed_from(h) for h in LIBS] + HARNESS
for tag, fx, extra in (("newgame_gau", "v0.44/wor-gau-v1", ""),
                       ("newgame_strago", "v0.44/wor-opera-v1", ""),
                       ("newgame_noclear", "v0.44/wor-gau-v1", "red")):
    d = f"{GOLDEN_DIR}/{fx}"
    deps = ng_common + [f"{d}/manifest.json", f"{d}/battery.sram"]
    env = f"OT6_RAM_POWERON=AllOnes OT6_SRAM_CHECKPOINT={d}"
    tail = ""
    if extra:
        deps.append("build/mutants/noclear.sfc")
        env += " OT6_ROM=build/mutants/noclear.sfc OT6_DBG=ff6/rom/ff6-en.dbg"
        tail = " red \"Gau's Rage list\""
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"{env} nice tools/build/run_tagged_suite.sh {Path(newgame_suite).stem} {tag} {out}{tail}",
           desc=f"suite {tag}", pool="side")
    qual.append(out)
    golden_outs.append(out)

# save_newcart (coverage-v064 risk 2): a new cartridge's first boot to its
# first battle, on a zeroed console and an all-ones one (the battery too),
# and on the mutant ngwipe, whose New Game signs its codex page without
# zeroing it: red on the all-ones console.
nc_common = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
             copy_if_changed_from(newcart_suite), "tools/build/run_tagged_suite.sh"] + \
    [copy_if_changed_from(h) for h in LIBS] + HARNESS
for tag, fill, mutant, want in (
        ("newcart_zero", "AllZeros", None, None),
        ("newcart_ones", "AllOnes", None, None),
        ("newcart_ngwipe", "AllOnes", "ngwipe", "the new game's codex page holds nothing")):
    deps = list(nc_common)
    env = f"OT6_RAM_POWERON={fill} OT6_ARTIFACT_DIR=build/results/tagged/{tag}"
    tail = ""
    if mutant:
        deps.append(f"build/mutants/{mutant}.sfc")
        env += f" OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg"
        tail = f" red \"{want}\""
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"{env} nice tools/build/run_tagged_suite.sh {Path(newcart_suite).stem} {tag} {out}{tail}",
           desc=f"suite {tag}" + (" (must go red)" if mutant else ""), pool="side")
    qual.append(out)

# battle_sixcodex (#566): a four-class save's revealed classes as the six
# classes show them in battle.  On a release's Mt. Kolts save (revealed
# weaknesses that kept their bit, and that moved); on that save with every
# class byte $FF (golden-saves/junk/v0.46-kolts-classff: bits that must add
# nothing); on that save with an O9 page of $3F bytes
# (junk/v0.46-kolts-six3f: the seed's row mask, and no rewrite); and on five
# mutants, each of which must turn the assertion it breaks red.
six_common = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
              copy_if_changed_from(sixcodex_suite), "tools/build/run_tagged_suite.sh"] + \
    [copy_if_changed_from(h) for h in LIBS] + HARNESS
SIX_REAL, SIX_FF, SIX_3F = "v0.46/kolts-summit-v1", "junk/v0.46-kolts-classff", "junk/v0.46-kolts-six3f"
for tag, fx, mutant, want in (
        ("sixcodex_real", SIX_REAL, None, None),
        ("sixcodex_classff", SIX_FF, None, None),
        ("sixcodex_six3f", SIX_3F, None, None),
        ("sixcodex_nosix", SIX_REAL, "nosix", "the slot's codex page is signed 'O9' after the load"),
        ("sixcodex_sixdrop", SIX_FF, "sixdrop", " in the page (species"),
        ("sixcodex_sixnoop", SIX_FF, "sixnoop", "EXACT: the page's class byte"),
        ("sixcodex_nomask", SIX_3F, "nomask", "MASK: a revealed class the body's row does not answer to is not drawn"),
        ("sixcodex_loadsix", SIX_REAL, "loadsix", "load2: the four-to-six rewrite has run once")):
    d = f"{GOLDEN_DIR}/{fx}"
    deps = six_common + [f"{d}/manifest.json", f"{d}/battery.sram"]
    env = f"OT6_SRAM_CHECKPOINT={d}"
    tail = ""
    if mutant:
        deps.append(f"build/mutants/{mutant}.sfc")
        env += f" OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg"
        tail = f" red \"{want}\""
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"{env} nice tools/build/run_tagged_suite.sh {Path(sixcodex_suite).stem} {tag} {out}{tail}",
           desc=f"suite {tag}", pool="side")
    qual.append(out)
    golden_outs.append(out)
# #566: the six-class suites on their mutants, each red for the reason
# named: battle_sixhud where katana draws the sword's cell, battle_sixchip
# where a sword's first reveal loads the daggers' line, battle_sixgau where
# GAU's body is a dagger.  Screenshots and
# states go to the run's own directory, not over the real suites' shots.
for tag, t, mutant, want in (
        ("sixhud_sixglyph", "battle_sixhud", "sixglyph", "the six classes draw six different tiles"),
        ("sixchip_sixmsg", "battle_sixchip", "sixmsg", "it is the class's"),
        # coverage-v064 risk 1: save slots 1 and 2, each mutant red at its own read
        ("saveslots_slot2load", "save_slots", "slot2load", "Continue slot 2: the live count"),
        ("saveslots_slot1load", "save_slots", "slot1load", "Continue slot 1: the live count"),
        ("saveslots_slot2save", "save_slots", "slot2save", "save 2 (1 -> 2): esper count"),
        ("saveslots_codex1", "save_slots", "codex1", "save 1 (3 -> 1): the slot's codex page is slot 3's"),
        ("saveslots_loadarm2", "save_slots", "loadarm2", "Continue slot 2: the load: Ot6CodexEnsure is handed slot 2's page"),
        ("saveas_codex1", "codex_saveas", "codex1", "first save into slot 1: the first save carried"),
        ("hiretower_hirenofield", "battle_hiretower", "hirenofield", "pass 4: the Interceptor comes"),
        ("hirepincer_hireside", "battle_hirepincer", "hireside", "swap 1: the slot stands out of sight"),
        ("hirepincer_hireghost", "battle_hirepincer", "hireghost", "pass 4: the Shadow comes"),
        # (his bare Fight's check or his raging one's, whichever the draw deals
        # first)
        ("sixgau_sixgau", "battle_sixgau", "sixgau", "RULE gau-blunt"),
        # #560: a Debilitator and its Mimic, one weakness whatever the boost
        ("gogomimic_mimicdebil", "battle_gogomimic", "mimicdebil", "M1: firing 1 of it adds four weaknesses"),
        # #571: the one order, Scan's order and the flush rewrite
        ("sixhud_octorder", "battle_sixhud", "octorder", "revealed: the spear cell is its glyph"),
        ("banner_flushaddr", "battle_banner", "flushaddr", "cell 0 present at vram"),
        # v0.57: a count that changed and changed back while uploads were held
        ("hudcount_shieldwant", "battle_hudcount", "shieldwant", "RULE held: no frame after the hold"),
        ("analyze_scanorder", "battle_analyze", "scanorder", "RULE scan-order"),
        # the damage rule as v0.53 set it, each mutant red at its own rule
        ("charweak_weakoff", "battle_charweak", "weakoff", "RULE char-weak"),
        ("charweak_halfoff", "battle_charweak", "halfoff", "RULE shielded-half"),
        ("laterhits_brk2x", "battle_laterhits", "brk2x", "RULE breaking-hit"),
        ("laterhits_nobrk", "battle_laterhits", "nobrk", "RULE broken-x2"),
        # #573 A1: the lines ride a critical hit's scroll on hudscroll
        ("hudscroll_hudscroll", "battle_hudscroll", "hudscroll", "RULE scroll:"),
        ("hudanim16_flushveil", "battle_hudanim16", "flushveil", "no hud cell rendered from a painted glyph"),
        # #573 point 3: the flashback's soldiers held to no HUD at all on the
        # screen watch (battle_flashmark runs it), a gauge or a mark brought back
        # (the lead: the screen watch's first violation, named in its FAIL
        # line; the mark: the watch's mark rule, "a mark ... is staged for
        # monster k ... which has no gauge", logged on the frame the suite's
        # own staged-mark assertion also fires)
        ("flashmark_nogaugelead", "battle_flashmark", "nogaugelead", "has no gauge, but its line"),
        ("flashmark_nogaugemark", "battle_flashmark", "nogaugemark", "is staged for monster"),
        # #585: Relm's list on oldportrait
        ("relmkit_oldportrait", "battle_relmkit", "oldportrait", "RULE makeup"),
        # #573 round three: the price on the cursor's move (battle_mantrarefuse
        # walks SABIN's Blitz list) on kitlag; the Dance list's price and
        # layout (battle_densekits, MOG's list) on danceneeded and dancegap.
        # They Continue captures, so they sit in this loop, which passes the
        # suite's TEST_ENV (the v0.55 replay: without it they ran nothing)
        ("mantrarefuse_kitlag", "battle_mantrarefuse", "kitlag", "the kit window's layout"),
        ("densekits_danceneeded", "battle_densekits", "danceneeded", "dance: the side window says"),
        ("densekits_dancegap", "battle_densekits", "dancegap", "alone on a line, from column 3"),
        ("densekits_danceraise", "battle_densekits", "danceraise", "RULE dance-raise"),
        ("densekits_thiefscroll", "battle_densekits", "thiefscroll", "RULE thief-scroll"),
        # v0.55 review: the storm dragon's recovered count drawn within 60
        # frames the HUD is drawn (battle_stormdrgn's window) on noupload
        ("stormdrgn_noupload", "battle_stormdrgn", "noupload", "drew the new count"),
        # v0.55 review: Dadaluma armed by exactly two spells, on either side
        ("dadaluma_dada3", "battle_dadaluma", "dada3", "the fan arms on his first turn after TWO spells"),
        ("dadaluma_dada1", "battle_dadaluma", "dada1", "the fan arms on his first turn after TWO spells"),
        # #569: each Tentacle and Ice Dragon mutant red at its own rule
        ("tentacles_tentshare", "battle_tentacles", "tentshare", "RULE one-claim"),
        ("tentacles_tentfell", "battle_tentacles", "tentfell", "fell: the fuse is snuffed"),
        ("tentacles_tenthold", "battle_tentacles", "tenthold", "fell: the fuse is snuffed"),
        ("tentaclefree_tentrelease", "battle_tentaclefree", "tentrelease", "RULE freed"),
        ("icedragon_icearm", "battle_icedragon", "icearm", "RULE arming"),
        # v0.61 (the v0.60 ombudsman): the Blue Dragon, each mutant red at its
        # own rule (build/attempts/wt/v061-bluedrgn/)
        ("bluedrgn_bluearm", "battle_bluedrgn", "bluearm", "blue none: with nobody Hasted it never speaks the line"),
        ("bluedrgn_blueslow", "battle_bluedrgn", "blueslow", "blue trade: it Slows itself on the turn it speaks"),
        ("bluedrgn_blueline", "battle_bluedrgn", "blueline", "blue: the line reads"),
        ("bluedrgn_blueself", "battle_bluedrgn", "blueself", "blue trade: at the first Hasted seat"),
        ("bluedrgn_bluerand", "battle_bluedrgn", "bluerand", "blue unhasted: the announced Rippler came"),
        ("bluedrgn_blueclear", "battle_bluedrgn", "blueclear", "blue trade: no Rippler without its line"),
        ("bluedrgn_bluerow", "battle_bluedrgn", "bluerow", "blue: the lit-fuse mark stands"),
        ("bluedrgn_bluekeep2", "battle_bluedrgn", "bluekeep2", "blue: the move does not fire when the boss recovers"),
        ("bluedrgn_bluekeep1", "battle_bluedrgn", "bluekeep1", "blue: the cancel left switch 1"),
        ("naturalmp_fullmp", "battle_naturalmp", "fullmp", "EDGAR enters battle with the save's own MP"),
        ("namebox_boxslid", "battle_namebox", "boxslid", "RULE slid"),
        # SETZER's Coin Toss, each mutant red at its own assertion
        ("cointoss_coinrate", "battle_cointoss", "coinrate", "level x 30, whatever the boost"),
        ("cointoss_coinclass", "battle_cointoss", "coinclass", "the class on every hit"),
        ("cointoss_cointhrows", "battle_cointoss", "cointhrows", "1 of 2 passes paid"),
        ("study_studyoff", "battle_study", "studyoff", "at 3 BP the study added exactly"),
        ("study_studyany", "battle_study", "studyany", "at 2 BP the study wrote nothing"),
        ("study_studyprice", "battle_study", "studyprice", "pays plain Scan's price"),
        ("namebox_boxkeep", "battle_namebox", "boxkeep", "RULE close"),
        # v0.59: B on a text box, each mutant red at its own rule
        ("fielddialogb_dlgbheld", "field_dialogb", "dlgbheld", "RULE b-held:"),
        ("fielddialogb_dlgbchoice", "field_dialogb", "dlgbchoice", "RULE choice:"),
        ("battledialogb_dlgbbheld", "battle_dialogb", "dlgbbheld", "RULE b-held: whelk:"),
        ("rideb_ridewait1", "field_rideb", "ridewait1", "RULE ride: paged with b, the ride stands still at wait 1"),
        ("rideb_ridewait2", "field_rideb", "ridewait2", "RULE ride: paged with b, the ride stands still at wait 2"),
        ("rideb_ridewait3", "field_rideb", "ridewait3", "RULE ride: paged with b, the ride stands still at wait 3"),
        # #593: bodies of one kind on one spot share one line (battle_stackline Continues wor-kt-atma-v1),
        # each mutant red at its own rule
        ("stackline_stackback", "battle_stackline", "stackback", "RULE top:"),
        ("stackline_stackdead", "battle_stackline", "stackdead", "RULE death:"),
        ("stackline_stackaim", "battle_stackline", "stackaim", "RULE target:"),
        ("stackline_stacklift", "battle_stackline", "stacklift", "the screen check: no violation"),
        ("stackline_stackrthold", "battle_stackline", "stackrthold", "RULE target:"),
        ("stackline_stackvanish", "battle_stackline", "stackvanish", "RULE vanish:"),
        ("stackline_numswap", "battle_stackline", "numswap", "RULE numswap:"),
        ("stackline_numgone", "battle_stackline", "numgone", "RULE numgone:"),
        ("stackline_numshut", "battle_stackline", "numshut", "RULE numshut:"),
        # v0.64: the break flash's white, drawn in the sprite (battle_palpush), each mutant red at its own rule
        ("palpush_palnowhite", "battle_palpush", "palnowhite", "RULE flash:"),
        ("palpush_palstuck", "battle_palpush", "palstuck", "RULE own:"),
        ("palpush_palpend", "battle_palpush", "palpend", "RULE own:"),
        # v0.64: these Continue captures, so they sit in this loop, which passes the suite's TEST_ENV (in
        # the other list they ran nothing: "boots by Continuing a battery ... no OT6_SRAM_CHECKPOINT was given")
        ("setzercursor_setzerclamp", "battle_setzercursor", "setzerclamp", "2: Down"),
        ("runekntpage_runicbounce", "menu_runekntpage", "runicbounce", "help line is line 11"),
        ("runekntpage_runepageopen", "menu_runekntpage", "runepageopen", "RuneKnt row is white"),
        ("stolengil_stolentake", "battle_stolengil", "stolentake", "RULE stolen"),
        # v0.65 systems coverage (build/attempts/wt/v065-systems/): each mutant red at its own rule
        ("cursormemory_memreset", "battle_cursormemory", "memreset", "RULE memory"),
        ("cursormemory_kitend", "battle_cursormemory", "kitend", "RULE scroll"),
        ("cursormemory_kitshort", "battle_cursormemory", "kitshort", "RULE short"),
        ("cursormemory_kitcross", "battle_cursormemory", "kitcross", "RULE cross"),
        ("shopsell_sellfull", "shop_sell", "sellfull", "RULE gil"),
        ("shopsell_selltotal", "shop_sell", "selltotal", "RULE window"),
        ("reequip_noempty", "field_reequip", "noempty", "RULE empty"),
        ("configspeed_hudstage", "battle_configspeed", "hudstage", "RULE hud"),
        ("multipad_multisingle", "battle_multipad", "multisingle", "RULE owner"),
        ("multipad_lrforeign", "battle_multipad", "lrforeign", "RULE foreign"),
        ("colosseumbets_colprize", "battle_colosseumbets", "colprize", "RULE record"),
        ("bossrematch_reloadcodex", "battle_bossrematch", "reloadcodex", "RULE reload"),
        # v0.65 abilities: Control's raised point charged
        ("control_cmdnoboost", "battle_control", "cmdnoboost", "RULE noboost"),
        ("leap_cmdnoboost", "battle_leap", "cmdnoboost", "RULE noboost"),
        ("ragetiers_ragecoin", "battle_ragetiers", "ragecoin", "RULE coin"),
        ("swdtech_swdmult", "battle_swdtech", "swdmult", "RULE nomult"),
        ("swdtech_swdprice", "battle_swdtech", "swdprice", "RULE price"),
        ("dances_dancestep", "battle_dances", "dancestep", "RULE steps"),
        ("relics_hairhalf", "battle_relics", "hairhalf", "RULE hairpin"),
        ("mpcrit_mpcrit", "battle_mpcrit", "mpcrit", "RULE price"),
        ("lockewor_stealtier", "battle_lockewor", "stealtier", "RULE level"),
        ("lores_lorex3", "battle_lores", "lorex3", "RULE price"),
        ("summons_lorex3", "battle_summons", "lorex3", "RULE price"),
        ("spells_reachprice", "battle_spells", "reachprice", "RULE price"),
        ("offering_offerboost", "battle_offering", "offerboost", "RULE swings"),
        ("gembox_gemone", "battle_gembox", "gemone", "RULE price"),
        # v0.65: the power-on RAM's button map left standing
        ("ctrl_ctrlkeep", "ctrl_poweron", "ctrlkeep", "RULE map: power-on"),
        # v0.65 ability fixes
        ("swdtech_ripostecost", "battle_swdtech", "ripostecost", "RULE riposte"),
        ("numsteady_numsway", "battle_numsteady", "numsway", "RULE steady:"),
        ("retort_ripostecost", "battle_retort", "ripostecost", "RULE riposte"),
        ("retort_stancefree", "battle_retort", "stancefree", "RULE pick"),
        ("gogomimic_tiermimic", "battle_gogomimic", "tiermimic", "M3: on every standing ally"),
        ("gogomimic_mimicspread", "battle_gogomimic", "mimicspread", "M3: on the ally CELES aimed at"),
        ("ultimafold_ultimaone", "battle_ultimafold", "ultimaone",
         "the folded Ultima strikes every standing enemy"),
        ("gogomimic_ultimaone", "battle_gogomimic", "ultimaone", "M2: on every standing enemy"),
        ("gogomimic_mimicmark", "battle_gogomimic", "mimicmark", "M2: its number is FF6's own"),
        ("gogomimic_mimicultima", "battle_gogomimic", "mimicultima", "M2: a copied Ultima's number is FF6's own"),
        ("gogomimic_mimicback", "battle_gogomimic", "mimicback", "M2: and his three points go back"),
        ("ragnarok_stalemark", "battle_ragnarok", "stalemark", "Ragnarok's Ultima takes the multiplier"),
        ("lores_calckept", "battle_lores", "calckept", "RULE boost"),
        ("spells_tierone", "battle_spells", "tierone", "RULE tier")):
    f = f"tools/tests/{t}.lua"
    deps = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
            copy_if_changed_from(f), "tools/build/run_tagged_suite.sh",
            f"build/mutants/{mutant}.sfc"] + [copy_if_changed_from(h) for h in LIBS] + HARNESS
    deps += fixture_deps(f)
    # a suite that Continues a capture (#571's battle_laterhits) takes its
    # TEST_ENV and the capture's inputs, as its own edge does
    tenv = TEST_ENV.get(t, "")
    if "OT6_SRAM_CHECKPOINT=tools/tests/golden-saves/" in tenv:     # a golden save (ctrl_poweron): the tracked battery
        gdir = tenv.split("OT6_SRAM_CHECKPOINT=")[1].split()[0]
        deps += [f"{gdir}/manifest.json", f"{gdir}/battery.sram"]
    elif "OT6_SRAM_CHECKPOINT=" in tenv:
        deps += sn.capture_inputs(ROOT, tenv.split(f"OT6_SRAM_CHECKPOINT={sn.CAPTURE_DIR}/")[1].split()[0])
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"{tenv + ' ' if tenv else ''}OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg "
               f"OT6_ARTIFACT_DIR=build/results/tagged/{tag} "
               f"nice tools/build/run_tagged_suite.sh {t} {tag} {out} red \"{want}\"",
           desc=f"suite {tag} (must go red)", pool="side")
    qual.append(out)

# #573: the opening's Vargas leg (Mt. Kolts's summit fights, formation $01C
# among them, then Vargas, SABIN alone at the end) played on each HUD mutant
# must fail its shield lines' screen watch (OT6_HUDSCREEN, gen_vargas): the
# numeral's line test gone (A5), the emptied party row's blank gone (A4).  (The
# scroll veil's mutant has battle_hudscroll: the scroll comes with a critical
# hit, which the leg's draw may not deal.)  It Continues the summit capture the Kolts
# leg made, publishes nothing, and its screenshots stay in its own directory.
for mutant in ("pipgone", "hudstage"):
    t, tag = "gen_vargas", f"vargas_{mutant}"
    f = f"tools/tests/{t}.lua"
    deps = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
            copy_if_changed_from(f), "tools/build/run_tagged_suite.sh",
            f"build/mutants/{mutant}.sfc"] + [copy_if_changed_from(h) for h in LIBS] + HARNESS
    deps += sn.capture_inputs(ROOT, "kolts-summit-v1")
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"OT6_NO_PUBLISH=1 OT6_TIMEOUT=1800 OT6_SRAM_CHECKPOINT={sn.CAPTURE_DIR}/kolts-summit-v1 "
               f"OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg "
               f"OT6_ARTIFACT_DIR=build/results/tagged/{tag} "
               f"nice tools/build/run_tagged_suite.sh {t} {tag} {out} red "
               f"\"[hudscreen] the shield lines' screen invariant failed\"",
           desc=f"gen_vargas on the mutant {mutant} (must go red)", pool="side")
    qual.append(out)

# #573 round two: the numeral's lift and the edge clamp each red at the screen
# watch.  battle_hudscreen (the guards' fight) on numline: the numeral's
# digits rest on a guard's line (2 frames, f782-783 on round two's ROM).
# battle_hudedge (kolts_cave, the battle type and one monster's x staged,
# declared) on hudclamp: a back attack's line past x=255; on hudclampmin: a
# left-edge line anchored in column 0.  gen_edgar (Figaro's M-TekArmor back
# attack, formation $1B2) on numline: the numerals land on the gauges
# (359 frames).  The legs boot their graph fixtures; nothing is published.
for tag, t, mutant, want in (
        ("hudscreen_numline", "battle_hudscreen", "numline", "clear of numerals"),
        # v0.56 review: the guards' fight on numscratch: the numeral lift
        # writes the hud builder's stage inside the NMI
        ("hudscreen_numscratch", "battle_hudscreen", "numscratch", "RULE nmi-stage: no write"),
        # v0.55 RC review: a hit on five or more targets (EDGAR's volley on
        # five Rhobites, the formation staged) on masslift: its numerals on the lines
        ("massnum_masslift", "battle_massnum", "masslift", "RULE mass-lift"),
        # #583: battle_framerate (the opening's field, formation $227 staged):
        # six lines rebuilt on every tick drop frames with a list open; a
        # halo budget counted whole on every frame drops more with an aura up
        ("framerate_linerebuild", "battle_framerate", "linerebuild", "list: at most 1% of the frames dropped"),
        ("nmireturn_highzero", "battle_nmireturn", "highzero", "RULE nmi-return:"),
        ("nmireturn_needhigh", "battle_nmireturn", "needhigh", "RULE nmi-return:"),
        ("retaliate_nocharge", "battle_retaliate_script", "nocharge", "the bank fell from"),
        ("thief_filch0", "battle_thief", "filch0", "Locke banked 2"),
        ("thief_filchcap", "battle_thief", "filchcap", "a Filch at 5 BP still takes the shield"),
        ("thief_regencap", "battle_thief", "regencap", "the cap: a regen at 5 banks nothing"),
        ("framerate_halowhole", "battle_framerate", "halowhole", "boost: at most"),
        # the halo clear of the numerals' bounce, each mutant at its own rule
        ("halonum_halonum", "battle_halonum", "halonum", "RULE strip:"),
        ("halonum_halorun", "battle_halonum", "halorun", "RULE strip:"),
        ("halonum_halobob", "battle_halonum", "halobob", "RULE steady:"),
        ("halonum_halogone", "battle_halonum", "halogone", "RULE whole:"),
        ("hudedge_hudclamp", "battle_hudedge", "hudclamp", "INVARIANT: in the back attack"),
        ("hudedge_hudclampmin", "battle_hudedge", "hudclampmin", "INVARIANT: in the front attack"),
        # v0.56 Gold Bear: battle_hudrows (kolts_cave, formation $178 and
        # the battle type staged) on hudrows: the bear's line behind the windows
        ("hudrows_hudrows", "battle_hudrows", "hudrows", "INVARIANT: in the front attack"),
        # v0.57: the Air Force's Speck (battle_speck) on toprow: its line over
        # the message box; on speckweak: weak to the magic it absorbs
        ("speck_toprow", "battle_speck", "toprow", "RULE top:"),
        ("speck_speckweak", "battle_speck", "speckweak", "RULE one cell: the Speck is weak to no element"),
        # #572: every weakness its cell, each mutant at its own rule
        ("weakcells_fourcells", "battle_weakcells", "fourcells", "RULE atma: the line shows a cell for each"),
        ("weakcells_widetail", "battle_weakcells", "widetail", "RULE tail:"),
        ("weakcells_wideclamp", "battle_weakcells", "wideclamp", "RULE edge:"),
        ("weakcells_absorbcell", "battle_weakcells", "absorbcell", "RULE absorb:"),
        ("weakcells_veilonce", "battle_weakcells", "veilonce", "RULE nmi:"),
        ("weakcells_numwide", "battle_weakcells", "numwide", "RULE busy:"),
        ("landshow_widegrow", "battle_landshow", "widegrow", "RULE late: Debilitator, a fifth weakness"),
        # #590: the lines while an attack plays
        ("effectlines_rasteroff", "battle_effectlines", "rasteroff", "RULE shown: Fire Beam"),
        ("effectlines_rastercut", "battle_effectlines", "rastercut", "RULE same: Fire Beam"),
        ("effectlines_rasterblack", "battle_effectlines", "rasterblack", "RULE same: Engulf"),
        ("effectlines_rasterblink", "battle_effectlines", "rasterblink", "RULE steady:"),
        ("effectlines_rasterslow", "battle_effectlines", "rasterslow", "RULE length:"),
        ("effectlines_rasterwide", "battle_effectlines", "rasterwide", "RULE width:"),
        ("numhold_numhold", "battle_numhold", "numhold", "RULE hold:"),
        ("numhold_numreturn", "battle_numhold", "numreturn", "RULE return:"),
        ("numshift_numshift", "battle_numshift", "numshift", "RULE shift:"),
        ("effectlines_rastertint", "battle_effectlines", "rastertint", "RULE tint: Fire Beam"),
        ("effectlines_nogive", "battle_effectlines", "nogive", "RULE same: Fire Beam"),
        ("effectlines_line39", "battle_effectlines", "line39", "RULE line39:"),
        ("handwindow_rasterhand", "battle_handwindow", "rasterhand", "RULE window:"),
        ("handwindow_rasternames", "battle_handwindow", "rasternames", "RULE field: none of the window's text"),
        ("pipcopy_pipthird", "battle_pipcopy", "pipthird", "RULE sent:"),
        ("pipcopy_pipdef", "battle_pipcopy", "pipdef", "RULE short: nothing is painted"),
        ("pipcopy_pipallies", "battle_pipcopy", "pipallies", "RULE sent:"),
        ("fightover_fightover", "battle_fightover", "fightover", "RULE held: victory"),
        ("fightover_scenenone", "battle_fightover", "scenenone", "RULE held: raft"),
        ("fightover_nofoe", "battle_fightover", "nofoe", "RULE glow: lines"),
        ("fightover_overraise", "battle_fightover", "overraise", "RULE held: gap"),
        ("fightover_ranaway", "battle_fightover", "ranaway", "RULE glow: run"),
        ("fightover_sceneall", "battle_fightover", "sceneall", "RULE middle:"),
        # #593: a raised point between two sets of enemies
        ("wavepoints_wavebusy", "battle_wavepoints", "wavebusy", "RULE wave: school"),
        ("wavepoints_wavehide", "battle_wavepoints", "wavehide", "RULE wave: sink"),
        ("wavepoints_noora", "battle_wavepoints", "noora", "RULE wave: sink"),
        ("fightover_noora", "battle_fightover", "noora", "RULE wave: hidden"),
        ("airforce_fuse_never", "battle_airforce", "fuse_never", "the break during the fuse cancels it"),
        ("atmaweapon_fuse_never", "battle_atmaweapon", "fuse_never",
         "atmaweapon: the break by Break spell during the fuse cancels it"),
        ("atmaweapon_fuse_no_trigger", "battle_atmaweapon", "fuse_no_trigger",
         "atmaweapon: monster switches 0 and 1 are clear after the cancel"),
        ("atmaweapon_atma_low_keeps", "battle_atmaweapon", "atma_low_keeps",
         "atmaweapon_low: monster switch 2 is clear after the cancel"),
        ("airforce_bayonce", "battle_airforce", "bayonce", "the Launcher comes only announced"),
        ("airforce_baygate", "battle_airforce", "baygate", "high: no line above 1,536 HP"),
        ("airforce_bayhigh", "battle_airforce", "bayhigh", "high: above 1,536 HP the bay fires Missiles only"),
        ("airforce_bayline", "battle_airforce", "bayline", "missilebay: the line reads"),
        ("airforce_bayrow", "battle_airforce", "bayrow", "missilebay: the lit-fuse mark stands"),
        ("airforce_baykeep", "battle_airforce", "baykeep", "monster switch 0 is clear after the cancel"),
        ("airforce_bayarm", "battle_airforce", "bayarm", "another Missile turn came between the cancel"),
        ("airforce_snuffunlit", "battle_airforce", "snuffunlit", "a break outside the fuse cancels nothing"),
        ("airforce_bodysnuff", "battle_airforce", "bodysnuff", "breaking the body cancelled no fuse of the bay's"),
        ("airforce_baydeath", "battle_airforce", "baydeath", "killed: no Launcher came from a bay that died"),
        ("airforce_deadlit", "battle_airforce", "deadlit", "killed: the lit bit (OT6_FUSE bit 0)"),
        ("shadowpinimmune_immunelift", "battle_shadowpin_immune", "immunelift",
         "throw 1: the train holds neither Slow nor Stop"),
        ("infernotake_stealmsg", "battle_infernotake", "stealmsg", "RULE stole: mug"),
        ("icehue_icedark", "battle_icehue", "icedark", "RULE hue:"),
        ("fled_scriptline", "battle_fled", "scriptline", "RULE check: Escape"),
        ("fled_awayline", "battle_fled", "awayline", "RULE check: Sneeze"),
        ("fled_fledline", "battle_fled", "fledline", "RULE line: Escape"),
        # an enemy thrown about takes only its own line with it
        ("thrownline_lineclose", "battle_thrownline", "lineclose", "RULE steady:"),
        ("thrownline_fadesoon", "battle_thrownline", "fadesoon", "RULE fade: Zinger"),
        # the arrows stop pulsing when the command is chosen
        ("arrowcalm_arrowcalm", "battle_arrowcalm", "arrowcalm", "RULE calm:"),
        ("arrowcalm_pipnames", "battle_arrowcalm", "pipnames", "RULE names:"),
        ("arrowcalm_hudstops", "battle_arrowcalm", "hudstops", "RULE calm:"),
        ("fled_fadeline", "battle_fled", "fadeline", "RULE bare: Escape"),
        ("fled_fadesoon", "battle_fled", "fadesoon", "RULE fade: Escape"),
        ("hudanim16_windcell", "battle_hudanim16", "windcell", "RULE fill:"),
        # points raised for a turn that is lost (battle_lostturn), each at its
        # own case
        ("lostturn_lostturn", "battle_lostturn", "lostturn", "RULE back: fell:"),
        ("lostturn_lostbegun", "battle_lostturn", "lostbegun", "RULE back: acting:"),
        # a tile mode flipped mid-frame (battle_hudanim16's last part)
        ("hudanim16_bgmode", "battle_hudanim16", "bgmode", "RULE flip:"),
        # the fuse's "!" on its plate (Dullahan, fought from the field:
        # a battle's own entry state holds the tiles already)
        ("dullahan_fuseplate", "battle_dullahan", "fuseplate", "RULE plate:"),
        # the top box on its way up
        ("boxopen_boxlayers", "battle_boxopen", "boxlayers", "RULE lines: five Slurms"),
        ("boxopen_boxhide", "battle_boxopen", "boxhide", "RULE early: five Slurms"),
        # a Condemned count in the boost glow
        ("condemnglow_condemnglow", "battle_condemnglow", "condemnglow", "RULE digits:"),
        ("condemnglow_condemnhigh", "battle_condemnglow", "condemnhigh", "RULE shape:"),
        # v0.56: battle_runesign (TunnelArmr's fight, played) on runeseen:
        # the sign up before the absorb's numeral
        ("runesign_runeseen", "battle_runesign", "runeseen", "RULE early/late/order"),
        # #582: the same suite on bladesign: a blade row's sign after its hit
        ("runesign_bladesign", "battle_runesign", "bladesign", "RULE blade:"),
        ("runesign_signwhite", "battle_runesign", "signwhite", "RULE colour:"),
        ("runesign_signblue", "battle_runesign", "signblue", "RULE rim: the ice sign"),
        ("clouds_clouds", "battle_clouds", "clouds", "RULE edged: over the sky"),
        # #582: a blade row's swing, each mutant red at its own rule
        ("bladeswing_noswing", "battle_bladeswing", "bladenoswing", "RULE swing: case 1 (swing, 0 BP): the swings"),
        ("bladeswing_norune", "battle_bladeswing", "bladenorune", "RULE swing: case 1 (swing, 0 BP): the hits that carried ice"),
        ("bladeswing_boost", "battle_bladeswing", "bladeboost", "RULE boost: case 3 (boost, 1 BP): the swings"),
        ("bladeswing_mute", "battle_bladeswing", "blademute", "RULE mute: case 10 (mute, 0 BP): the swings"),
        # #573 point 1: the kit window's layout (battle_walletmp, SABIN's
        # Blitz and EDGAR's Tools on the Kolts ledge) on kitgap: the names in
        # the cursor's columns; on kitneeded: the side window's price stale
        ("walletmp_kitgap", "battle_walletmp", "kitgap", "the kit window's layout"),
        ("walletmp_kitneeded", "battle_walletmp", "kitneeded", "the kit window's layout"),
        # #579: every converted list scrolled and boosted, on listring
        ("listscroll_listring", "battle_listscroll", "listring", "RULE rows"),
        # #589: the lists' words, and L+R, each mutant at its own rule
        ("listwords_gilmp", "battle_listwords", "gilmp", "RULE gil: Coin Toss at level"),
        ("listwords_gilone", "battle_listwords", "gilone", "RULE gil: Coin Toss at level"),
        ("listwords_gilwide", "battle_listwords", "gilwide", "RULE wide:"),
        ("listwords_breakname", "battle_listwords", "breakname", "RULE name:"),
        ("pagehelp_pagehelp", "menu_pagehelp", "pagehelp", "RULE help:"),
        ("pagehelp_dancehue", "menu_pagehelp", "dancehue", "RULE white:"),
        ("pagehelp_pageface", "menu_pagehelp", "pageface", "RULE page:"),
        ("runboost_runraise", "battle_runboost", "runraise", "RULE run: command window, 0 pending, both at once"),
        ("runboost_runopen", "battle_runboost", "runopen", "RULE open:"),
        ("runboost_runkeep", "battle_runboost", "runkeep", "RULE run: command window, 0 pending, L first"),
        ("runboost_runsoon", "battle_runboost", "runsoon", "RULE roll:"),
        ("runboost_runfar", "battle_runboost", "runfar", "RULE long:"),
        ("runboost_runstale", "battle_runboost", "runstale", "RULE exit:"),
        ("runboost_runreel", "battle_runboost", "runreel", "RULE exit: the reels"),
        ("runboost_rununseen", "battle_runboost", "rununseen", "RULE unseen:"),
        # #591: the element icons, each mutant red at its own rule
        ("elemicons_elemspell", "battle_elemicons", "elemspell", "RULE spell:"),
        ("elemicons_elemrandom", "battle_elemicons", "elemrandom", "RULE none:"),
        ("elemicons_elemarmour", "battle_elemicons", "elemarmour", "RULE armour:"),
        ("elemicons_elemrow", "battle_elemicons", "elemrow", "RULE row:"),
        ("elemicons_elemtool", "battle_elemicons", "elemtool", "RULE kit:"),
        ("elemicons_signblue", "battle_elemicons", "signblue", "RULE rim:"),
        ("elemicons_elemgap", "battle_elemicons", "elemgap", "RULE after:"),
        ("elemicons_elemtypegap", "battle_elemicons", "elemtypegap", "RULE after:"),
        ("elemicons_menugap", "menu_elemicons", "menugap", "RULE after:"),
        ("elemicons_menuspell", "menu_elemicons", "menuspell", "RULE spell:"),
        ("elemicons_menustale", "menu_elemicons", "menustale", "RULE stale:"),
        ("elemicons_menuhue", "menu_elemicons", "menuhue", "RULE colour:"),
        ("elemicons_menuprice", "menu_elemicons", "menuprice", "RULE price:"),
        ("elemicons_kindmenu", "menu_elemicons", "kindmenu", "RULE kind:"),
        ("elemicons_kindlist", "battle_elemicons", "kindlist", "RULE row:"),
        # #592: what a grey row is short of, Short's window, the SwdTech page
        ("needs_needpoints", "battle_needs", "needpoints", "RULE points:"),
        ("needs_needmp", "battle_needs", "needmp", "RULE mp:"),
        ("needs_needgift", "battle_needs", "needgift", "RULE gift:"),
        ("needs_needfont", "battle_needs", "needfont", "RULE font:"),
        ("needs_needsound", "battle_needs", "needsound", "RULE buzz:"),
        ("elemicons_kittype", "battle_elemicons", "kittype", "RULE kit:"),
        ("short_shortmap", "battle_short", "shortmap", "RULE whole:"),
        ("short_shortrow", "battle_short", "shortrow", "RULE points:"),
        ("short_shortbeam", "battle_short", "shortbeam", "RULE points:"),
        ("short_shorthold", "battle_short", "shorthold", "RULE points:"),
        ("short_shortstale", "battle_short", "shortstale", "RULE fresh:"),
        ("short_pipdef", "battle_short", "pipdef", "RULE box:"),
        ("short_shortlive", "battle_short", "shortlive", "RULE box:"),
        ("blitzpage_blitzhelp", "menu_blitzpage", "blitzhelp", "RULE help:"),
        ("swdpage_swdwords", "menu_swdtechpage", "swdwords", "RULE words:"),
        ("swdpage_swdhelp", "menu_swdtechpage", "swdhelp", "RULE help:"),
        ("swdpage_swdicon", "menu_swdtechpage", "swdicon", "RULE slot:"),
        ("swdpage_swddrawn", "menu_swdtechpage", "swddrawn", "RULE drawn:"),
        ("swdpage_swdone", "menu_swdtechpage", "swdone", "RULE help:"),
        ("swdpage_pickswd", "menu_swdtechpage", "pickswd", "RULE once"),
        ("ragepage_pickrage", "menu_ragepage", "pickrage", "RULE once"),
        ("lorepage_picklore", "menu_lorepage", "picklore", "RULE once"),
        ("lorepage_lorefree", "menu_lorepage", "lorefree", "RULE words:"),
        ("ragepage_swdwords", "menu_ragepage", "swdwords", "RULE words:"),
        ("ragepage_swdhelp", "menu_ragepage", "swdhelp", "RULE help:"),
        ("lorepage_loreprice", "menu_lorepage", "loreprice", "RULE words:"),
        ("lorepage_lorehelp", "menu_lorepage", "lorehelp", "RULE help:"),
        ("padread_padwait", "battle_padread", "padwait", "RULE true:"),
        ("padread_padagain", "battle_padread", "padagain", "RULE true:"),
        ("padread_padbound", "battle_padread", "padbound", "RULE bound:"),
        ("lrtap_lrlatch", "battle_lrtap", "lrlatch", "RULE tap:"),
        ("lrtap_lrsingle", "battle_lrtap", "lrsingle", "RULE two:"),
        ("lrtap_lrlate", "battle_lrtap", "lrlate", "RULE late:"),
        ("lrtap_lrpause", "battle_lrtap", "lrpause", "RULE shut:"),
        ("lrtap_lrpick", "battle_lrtap", "lrpick", "RULE pick:"),
        ("lrpick_lrparty", "battle_lrpick", "lrparty", "RULE pick: Cure"),
        ("lrpick_lrrest", "battle_lrpick", "lrrest", "RULE drawn:"),
        ("lrtap_lrcmd", "battle_lrtap", "lrcmd", "RULE before:"),
        ("lrtap_lrstage", "battle_lrtap", "lrstage", "RULE before:"),
        # #587: a boosted two-weapon Fight on offhand
        ("mainhand_offhand", "battle_mainhand", "offhand", "RULE main-hand"),
        # #586: the five Slurms' Makeup on canvas
        ("paintcanvas_canvas", "battle_paintcanvas", "canvas", "RULE canvas"),
        # the painter's effects on an ally, each at its own rule
        ("paintally_paintkeep", "battle_paintally", "paintkeep", "RULE palette"),
        ("paintally_landgift", "battle_paintally", "landgift", "RULE star: slurms, Makeup: nothing shows before"),
        ("paintally_paintlate", "battle_paintally", "paintlate", "RULE star: slurms, Makeup: seat"),
        ("paintally_paintlong", "battle_paintally", "paintlong", "RULE length"),
        ("paintally_painttiles", "battle_paintally", "painttiles", "RULE tiles"),
        ("paintally_canvas", "battle_paintally", "canvas", "RULE stray"),
        ("paintally_starclock", "battle_paintally", "starclock", "RULE glint"),
        # Tritoch, who answers a Sketch, and a Painter row on an ally
        ("allytarget_repick", "battle_allytarget", "repick", "RULE counter: Makeup: Tritoch does not run"),
        ("allytarget_bestowpick", "battle_allytarget", "bestowpick", "RULE counter: Bestow on an ally in Retort"),
        # #580: each display's own mutant, red at its own action
        ("landshow_landweak", "battle_landshow", "landweak", "RULE early: Debilitator"),
        ("landshow_landpip", "battle_landshow", "landpip", "RULE early: Filch"),
        ("landshow_landgift", "battle_landshow", "landgift", "RULE early: Makeup"),
        ("landshow_landpaint", "battle_landshow", "landpaint", "RULE early: Still Life"),
        # the v0.63 World of Balance audit's fixes
        ("cleave_cleavemp", "battle_cleave", "cleavemp", "row 2 (3 BP) is no Cleave"),
        ("bushidoloadout_cleavemp", "battle_bushidoloadout", "cleavemp", "max MP 96: row 0"),
        ("ragelist_ragelist", "battle_ragelist", "ragelist", "the side window's price line reads"),
        ("denselists_summonbox", "battle_denselists", "summonbox", "under the summon window"),
        # the v0.63 World of Ruin audit's fixes
        ("chadarnook_chadclock", "battle_chadarnook", "chadclock", "RULE across: his counter's swap restarts"),
        ("anyweapon_anyrow", "battle_anyweapon", "anyrow", "RULE any"),
        ("nogaugeline_nogauge", "battle_nogaugeline", "nogauge", "RULE quiet"),
        # v0.65: a gauged body's banner kept beside a gaugeless one (#596); an
        # open list priced again as the fight is decided (#595)
        ("nogaugeline_nobanner", "battle_nogaugeline", "nobanner", "RULE banner"),
        ("fightover_listredraw", "battle_fightover", "listredraw", "RULE list")):
    f = f"tools/tests/{t}.lua"
    deps = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
            copy_if_changed_from(f), "tools/build/run_tagged_suite.sh",
            f"build/mutants/{mutant}.sfc"] + [copy_if_changed_from(h) for h in LIBS] + HARNESS
    deps += fixture_deps(f)
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg "
               f"OT6_ARTIFACT_DIR=build/results/tagged/{tag} "
               f"nice tools/build/run_tagged_suite.sh {t} {tag} {out} red \"{want}\"",
           desc=f"suite {tag} (must go red)", pool="side")
    qual.append(out)
# v0.56: South Figaro's leg (the Merchant's Steal fights, formation 43: the
# Merchant turns into the B.Day Suit, a body with no gauge but an element
# weakness) on nogaugeweak: its line draws a grey '?' (598 frames on the
# survey of v0.56's first replay)
for mutant in ("nogaugeweak",):
    t, tag = "gen_sfigaro", f"sfigaro_{mutant}"
    f = f"tools/tests/{t}.lua"
    deps = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
            copy_if_changed_from(f), "tools/build/run_tagged_suite.sh",
            f"build/mutants/{mutant}.sfc"] + [copy_if_changed_from(h) for h in LIBS] + HARNESS
    deps += [f"build/states/locke_scenario.{x}" for x in ("mss.lua", "mss", "stamp")]
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"OT6_NO_PUBLISH=1 OT6_TIMEOUT=2400 "
               f"OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg "
               f"OT6_ARTIFACT_DIR=build/results/tagged/{tag} "
               f"nice tools/build/run_tagged_suite.sh {t} {tag} {out} red "
               f"\"[hudscreen] the shield lines' screen invariant failed\"",
           desc=f"gen_sfigaro on the mutant {mutant} (must go red)", pool="side")
    qual.append(out)
for mutant in ("numline",):
    t, tag = "gen_edgar", f"edgar_{mutant}"
    f = f"tools/tests/{t}.lua"
    deps = [copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR),
            copy_if_changed_from(f), "tools/build/run_tagged_suite.sh",
            f"build/mutants/{mutant}.sfc"] + [copy_if_changed_from(h) for h in LIBS] + HARNESS
    deps += [f"build/states/figaro_entry.{x}" for x in ("mss.lua", "mss", "stamp")]
    out = f"build/results/tagged/{tag}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"OT6_NO_PUBLISH=1 OT6_TIMEOUT=2400 "
               f"OT6_ROM=build/mutants/{mutant}.sfc OT6_DBG=ff6/rom/ff6-en.dbg "
               f"OT6_ARTIFACT_DIR=build/results/tagged/{tag} "
               f"nice tools/build/run_tagged_suite.sh {t} {tag} {out} red "
               f"\"[hudscreen] the shield lines' screen invariant failed\"",
           desc=f"gen_edgar on the mutant {mutant} (must go red)", pool="side")
    qual.append(out)

# ------------------------------------------------------------------ checks --
def check(name, cmd, deps, desc=None):
    out = f"build/checks/{name}.ok"
    w.edge([out], "sh", implicit=deps,
           cmd=f"{cmd} && mkdir -p build/checks && touch {out}",
           desc=desc or name)
    qual.append(out)


check("golden_saves",
      "python3 tools/golden_saves.py --selftest && python3 tools/golden_saves.py verify",
      ["tools/golden_saves.py", "tools/check_save_layout.py", "tools/roster.py",
       "tools/savestate_party.py", "docs/design/save-layout.md",
       "tools/tests/lib/sram_checkpoint.py", f"{GOLDEN_DIR}/MANIFEST.json"]
      + [f"{fx}/{n}" for fx in golden_fixtures for n in ("manifest.json", "battery.sram")])
# A New Game's first save (#389): the play from power-on saves for the first
# time at world-narshe-v1 (gen_worldmap); that capture's slot is signed,
# version 2, with its reserves zero and its loadouts AUTO.
fs_key = "world-narshe-v1"
check("first_save_signed",
      f"python3 tools/golden_saves.py firstsave {sn.CAPTURE_DIR}/{fs_key}",
      ["tools/golden_saves.py", "tools/check_save_layout.py", "docs/design/save-layout.md"]
      + sn.capture_inputs(ROOT, fs_key))
# #389: the next release's notes already carry the save line the cut checks
check("notes_saves", "python3 tools/golden_saves.py notes docs/release-notes-next.md",
      ["tools/golden_saves.py", "docs/release-notes-next.md", f"{GOLDEN_DIR}/MANIFEST.json"])
# #391: the tracked instruction booklet (docs/manual) was built from today's
# sources; a hash comparison, no browser (tools/manual/build.py --check)
check("manual_pdf", "python3 tools/manual/build.py --check",
      ["tools/manual/build.py", "tools/manual/manual.html", "tools/manual/manual.css",
       "tools/manual/checks.js", "docs/PLAYING.md", "docs/manual/ot6-manual.stamp"]
      + glob("tools/manual/fonts/*") + glob("tools/manual/img/*.png")
      + glob("docs/manual/*.pdf"))
# `ninja golden`: every golden save and the checks on the set and the layout
w.edge(["golden"], "phony", golden_outs + ["build/checks/golden_saves.ok", "build/checks/save_layout.ok"])


test_luas = glob("tools/tests/*.lua") + glob("tools/tests/lib/*.lua")
# Covers stamp_status and the legacy-stamp adoption (--adopt-stamps), both
# of which shell into savestate_stamp.sh; the adoption half also probes the
# installed ninja's build-log columns on a mock graph.
check("compose_selftest", "python3 tools/tests/lib/compose.py --selftest",
      ["tools/tests/lib/compose.py", "tools/tests/lib/decode_b64.py",
       "tools/tests/lib/savestate_stamp.sh",
       "tools/tests/lib/lua_fingerprint.py", "tools/build/rom_version.py"]
      + LIBS)
# The version fields and the ROM identity that masks them (one mutant per
# property: a flip outside the fields moves the identity, inside does not).
check("rom_version_selftest", "python3 tools/build/rom_version.py selftest",
      ["tools/build/rom_version.py", "ff6/include/ot6_version.inc",
       "ff6/tools/fix_checksum.py"]
      + glob("tools/char_table/*_en.json", "ff6"))
check("sram_selftest", "python3 tools/tests/lib/sram_checkpoint.py selftest",
      ["tools/tests/lib/sram_checkpoint.py"])
# The power-on fill (docs/TOOLING.md "Uninitialised memory"): its fence, its
# comparison and its report, without an emulator.  The fill runs themselves
# are on demand, in trees of their own.
check("fill_selftest",
      "python3 tools/fill_line.py --selftest && python3 tools/fill_diff.py --selftest"
      " && python3 tools/rbw_report.py --selftest",
      ["tools/fill_line.py", "tools/fill_diff.py", "tools/rbw_report.py",
       "tools/tests/lib/compose.py", "tools/tests/lib/poweron_fill.lua",
       "tools/tests/lib/read_before_write.lua", "tools/uninit_waivers.txt",
       "docs/design/save-layout.md"])
check("verdict_selftest", "sh tools/tests/run.sh --verdict-selftest",
      ["tools/tests/run.sh"])
# #536: a run publishes a state into build/states only from the edge that
# names it; a lab, a hand run or a suite publishes none
check("publish_selftest", "sh tools/tests/run.sh --publish-selftest",
      ["tools/tests/run.sh"])
# #548: every rule of the written graph that can start an emulator unsets
# the lab levers (the generic sh rule and the suite rule among them)
check("lever_fence", "python3 tools/tests/lib/savestate_ninja.py --lever-fence build.ninja",
      ["build.ninja", "tools/tests/lib/savestate_ninja.py"])
# The weapon classes' names and bits are ot6_class.asm's, and every Python
# tool that reads a class byte takes them from tools/ot6_class.py (#566: the
# four-class literals four tools carried, and a ROM signature spelled in
# them, all broke at once when the classes became six).
CLASS_SRC = ["tools/ot6_class.py", "ff6/src/battle/ot6_class.asm"]
check("ot6_class_selftest", "python3 tools/ot6_class.py --selftest",
      CLASS_SRC + ["ff6/src/battle/ot6_hud.asm", "ff6/src/battle/ot6_break_floor.inc"])
# The break floor is generated (ff6/tools/gen_break_floor.py): the table and
# its review on disk are what the generator writes from the monster names and
# its own child rule, with no other input (#566: the six-class migration fed
# it the split's json; it stands on its own again).
check("break_floor", "python3 ff6/tools/gen_break_floor.py --check",
      ["ff6/tools/gen_break_floor.py", "ff6/tools/break_floor_review.txt",
       "ff6/src/battle/ot6_break_floor.inc", "ff6/src/battle/ot6_hud.asm",
       "ff6/src/text/monster_name_en.json"] + CLASS_SRC)
check("boss_rows", "python3 tools/check_boss_rows.py",
      ["tools/check_boss_rows.py", "docs/design/bosses-wob.md",
       "ff6/src/battle/ot6_hud.asm", "ff6/src/battle/ot6_break.asm",
       "ff6/src/battle/ot6_break_floor.inc", "ff6/src/battle/monster_prop.dat"] + CLASS_SRC)
# THE RATCHET (owner, 2026-09-01): zero no-key formations anywhere, as a
# hard build gate -- an encounter nobody can chip cannot ship, so a
# claimed-tuned area deterministically cannot hide one.  The audit's
# party-hands model may only tighten (the audit's header says what it holds
# under six classes, and its --selftest holds the gate to its mutants).
# The gate's verdict is ROM data only; the tuning claim (#287), read from
# the generator logs, is a report, so the gate runs with --gate, reads no
# log and depends on no state: `ninja build/checks/break_coverage_ratchet.ok`
# alone builds the ROM, not the line (#536).  The claim:
# `python3 tools/audit_break_coverage.py` after the line has played.
check("break_coverage_ratchet",
      "python3 tools/audit_break_coverage.py --selftest"
      " && python3 tools/audit_break_coverage.py --gate",
      ["tools/audit_break_coverage.py", "build/ot6.sfc"] + CLASS_SRC + [
       "ff6/src/battle/ot6_hud.asm", "ff6/src/battle/ot6_break_floor.inc",
       "ff6/src/field/map_prop.dat",
       "ff6/src/field/sub_battle_group.dat",
       "ff6/src/field/rand_battle_group.dat",
       "ff6/src/field/world_battle_group.dat",
       "ff6/src/battle/battle_monsters.dat",
       "ff6/src/battle/monster_prop.dat",
       "ff6/src/text/monster_name_en.dat"])
# One row per species (#157): Ot6SeedShields takes the FIRST match, so a
# second Ot6ShieldTbl/Ot6ElemAddTbl row for a species is dead code that
# reads as authored.  Source and the shipped ROM table must agree row for
# row.  And the coverage ratchet (v0.45): every species a reachable formation
# holds (the pools, the event battles a script calls, the chests, the ai's
# formation changes, the colosseum) has a row -- zero ride the generated
# floor -- and the rows under Ot6ShieldTblUnreached, the 0-shield markers for
# bodies no reachable formation holds, stay unreached.
check("shield_rows",
      "python3 tools/check_shield_rows.py --selftest"
      " && python3 tools/check_shield_rows.py",
      ["tools/check_shield_rows.py", "build/ot6.sfc"] + CLASS_SRC + [
       "ff6/src/battle/ot6_hud.asm", "ff6/src/battle/ot6_break.asm",
       "ff6/src/field/map_prop.dat", "ff6/src/field/sub_battle_group.dat",
       "ff6/src/field/rand_battle_group.dat",
       "ff6/src/field/world_battle_group.dat",
       "ff6/src/field/event_battle_group.dat",
       "ff6/src/field/trigger/treasure_prop.dat",
       "ff6/src/battle/cond_battle.dat", "ff6/src/battle/battle_monsters.dat",
       "ff6/src/battle/ai_script.asm", "ff6/src/world/train_script.asm",
       "ff6/src/world/ctrl.asm", "ff6/src/field/event.asm",
       "ff6/src/menu/colosseum.asm", "ff6/include/const.inc",
       "ff6/src/battle/battle_main.asm"] + sorted(glob("ff6/src/event/*.asm"))
      + glob("src/event/*.asm", "ff6"))
# --strict-holders (#566): the holder rule is enforced over the declared areas (sealed-gate, vector-factory, zozo):
# a sole weapon key two real holders hold, or one the story forces in.  The opening's accepted misses (Actaneon,
# Anguiform, Beakor: docs/design/opening.md "holder rule") lie outside the declared areas.
check("break_reach", "python3 tools/check_break_reach.py --strict-holders",
      ["tools/check_break_reach.py", "tools/check_boss_rows.py", "tools/ot6_class.py",
       "ff6/src/battle/battle_main.asm", "ff6/src/battle/ot6_break_floor.inc",
       "ff6/src/menu/item_prop_en.dat", "ff6/src/field/char_prop.asm"]
      + glob("src/battle/ot6_*.asm", "ff6"))
# #566, #568: the area dress's table (M.LEG_SPECIES, ot6_field.lua).  It is the built ROM's: every species the pools of
# each leg's ground hold (leg_ground.txt: the maps, the world map's battle cells, the event battles), so no draw is in it;
# and the replayed line's legs walked no ground and met no battle it lacks.
check("leg_species", "python3 tools/six_classes/map_battles.py --selftest && python3 tools/six_classes/leg_species.py --check && "
      "python3 tools/six_classes/leg_species.py --covers build/states",
      ["tools/six_classes/leg_species.py", "tools/six_classes/leg_ground.txt", sn.GRAPH, "tools/six_classes/stages.py",
       "tools/six_classes/map_battles.py", "tools/tests/checkpoints/wor-island-v1/wor-island.sram",
       "ff6/src/event/event_main.asm", "ff6/src/event/npc_prop.asm", "ff6/src/event/event_trigger.asm",
       "ff6/src/event/map_init_event.asm", "ff6/src/field/init_npc_switch.dat", "ff6/src/world/ctrl.asm",
       "tools/savestate_party.py",
       "tools/route_data.py", "tools/ot6_class.py", "tools/tests/lib/ot6_field.lua", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc")] + all_stamps)
# The $1600-$1FFF save block is a compatibility contract
# (docs/design/save-layout.md): every OT6 symbol in it is documented at the
# address and width the build assembled it at, no two fields overlap, and none
# sits outside the free scrap.  Reads the assembled addresses from ff6-en.dbg,
# co-emitted with the ROM, so the copy_if_changed edge re-runs it when the ROM
# changes.
# #389: and the whole battery is: the battery map's rows tile it, each
# row's anchor is where the build puts that range, every OT6 SRAM symbol and
# every literal SRAM address in the source lands in a range the map says is
# written, the magic words are the assembled ones, and the vanilla save code
# still copies, sums and clears what the map assumes.
check("save_layout",
      "python3 tools/check_save_layout.py --selftest"
      " && python3 tools/check_save_layout.py --rom build/ot6.sfc",
      ["tools/check_save_layout.py", "docs/design/save-layout.md",
       copy_if_changed_from("build/ot6.sfc")]
      + glob("src/**/*.asm", "ff6") + glob("src/**/*.inc", "ff6"))
# #552: Leo's grave scene: OT6_LEO_DLG names the scene's 17 dialogue entries
# (each checked by its opening text), every line fits the box with the widest
# names a player can give, and the code's and the event script's
# OT6_LEO_SWITCH agree; the selftest runs one mutant per rule.
check("leo_reveal",
      "python3 tools/check_leo_reveal.py --selftest && python3 tools/check_leo_reveal.py",
      ["tools/check_leo_reveal.py", "ff6/src/text/dlg1_en.json", copy_if_changed_from("build/ot6.sfc")])
# #305: the natural magic and the Esper spell lists are the planned ones
# (kits.md, magicite.md, magicite-tube-six.md), and none grants a higher
# spell tier (guidelines.md, "Stronger spells come from boosting, never from
# a list").  Reads the grant tables and Ot6FoldTbl out of the built ROM at
# the addresses ff6-en.dbg records; the selftest runs one mutant per rule.
# #432: Ot6StudyTbl (species -> the lores its AI script can cast) is the
# scripts' own list; the selftest runs one mutant per rule.
check("study_table",
      "python3 tools/check_study_table.py --selftest"
      " && python3 tools/check_study_table.py",
      ["tools/check_study_table.py", copy_if_changed_from("build/ot6.sfc")])
# #388: Pearl Wind heals as much as Strago's max HP (AttackerEffect_1b reads
# $3C1C,y, not vanilla's current HP); the selftest's mutant is the vanilla load.
check("pearl_wind",
      "python3 tools/check_pearl_wind.py --selftest"
      " && python3 tools/check_pearl_wind.py",
      ["tools/check_pearl_wind.py", "ff6/rom/ff6-en.dbg", copy_if_changed_from("build/ot6.sfc")])
# #553: every monster's shield line the game can deal starts at column 2 or
# later, so Shadow's mark (anchor - 2, #546) always has its cell: the HUD's
# placement modelled from the formation data per battle type, the model
# held against the positions a lab read live, over the formations
# check_shield_rows.py's reachability walk finds.
check("hud_columns",
      "python3 tools/check_hud_columns.py --selftest",
      ["tools/check_hud_columns.py", "tools/check_shield_rows.py", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc"),
       "ff6/src/field/map_prop.dat", "ff6/src/field/sub_battle_group.dat",
       "ff6/src/field/rand_battle_group.dat",
       "ff6/src/field/world_battle_group.dat",
       "ff6/src/field/event_battle_group.dat",
       "ff6/src/field/trigger/treasure_prop.dat",
       "ff6/src/battle/cond_battle.dat", "ff6/src/battle/battle_monsters.dat",
       "ff6/src/battle/ai_script.asm", "ff6/src/world/train_script.asm",
       "ff6/src/world/ctrl.asm", "ff6/src/field/event.asm",
       "ff6/src/menu/colosseum.asm", "ff6/include/const.inc",
       "ff6/src/battle/battle_main.asm"] + sorted(glob("ff6/src/event/*.asm"))
      + glob("src/event/*.asm", "ff6"))
# v0.56 (the Gold Bear): every gauged monster's shield line the game can deal
# lands on a battlefield row above the windows and clear of every other
# line: the builder's row and clear-row search modelled from the formation
# data per battle type, held against rows a lab read live.
check("hud_rows",
      "python3 tools/check_hud_rows.py --selftest",
      ["tools/check_hud_rows.py", "tools/check_hud_columns.py", "tools/check_shield_rows.py", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc"),
       "ff6/src/field/map_prop.dat", "ff6/src/field/sub_battle_group.dat",
       "ff6/src/field/rand_battle_group.dat",
       "ff6/src/field/world_battle_group.dat",
       "ff6/src/field/event_battle_group.dat",
       "ff6/src/field/trigger/treasure_prop.dat",
       "ff6/src/battle/cond_battle.dat", "ff6/src/battle/battle_monsters.dat",
       "ff6/src/battle/ai_script.asm", "ff6/src/world/train_script.asm",
       "ff6/src/world/ctrl.asm", "ff6/src/field/event.asm",
       "ff6/src/menu/colosseum.asm", "ff6/include/const.inc",
       "ff6/src/battle/battle_main.asm"] + sorted(glob("ff6/src/event/*.asm"))
      + glob("src/event/*.asm", "ff6"))
# #566: the six weapon classes' tables in the built ROM against the design
# (every item's class byte, each weapon's icon and type word, the HUD's
# glyph cells and their art, the skill and kit rows, the six messages).  The
# selftest's mutants change one byte each; the mutant ROM sixpike (the
# Mithril Pike's byte a sword's) must fail the weapon rule.
check("six_classes",
      "python3 tools/check_six_classes.py --selftest"
      " && python3 tools/check_six_classes.py"
      " && python3 tools/check_six_classes.py --rom build/mutants/sixpike.sfc --red weapon",
      ["tools/check_six_classes.py", "ff6/rom/ff6-en.dbg", copy_if_changed_from("build/ot6.sfc"),
       "build/mutants/sixpike.sfc", "ff6/tools/char_table/text_en.json",
       "ff6/tools/char_table/small_symbols_en.json"])
# #591: the data the element icons' layout counts on (one element a weapon, a
# black dot under each elemental spell, room after the names); the selftest
# breaks each rule once.
check("elem_icons",
      "python3 tools/check_elem_icons.py --selftest && python3 tools/check_elem_icons.py",
      ["tools/check_elem_icons.py", "ff6/rom/ff6-en.dbg", copy_if_changed_from("build/ot6.sfc")])
# #571: one weakness order (Octopath's, with OT6's keys) everywhere a row or
# the six types are listed: the ROM's draw-order table the HUD walks, and the
# lists and tables of the player docs, the booklet's source and the school's
# advisor.  The selftest swaps two keys in each kind of place.
check("weak_order",
      "python3 tools/check_weak_order.py --selftest && python3 tools/check_weak_order.py",
      ["tools/check_weak_order.py", "ff6/rom/ff6-en.dbg", copy_if_changed_from("build/ot6.sfc"),
       "docs/PLAYING.md", "docs/DESIGN.md", "docs/design/weapon-classes.md", "docs/release-notes-next.md",
       "README.md", "tools/manual/manual.html", "ff6/src/text/dlg1_en.json", "docs/design/narshe-school.md",
       "docs/design/kits.md", "docs/design/multi-hit.md", "docs/design/bosses-wor.md"])
# #574: the player's text (the guide, the booklet's source, the school's
# strings, the README's player part) is written for a first-time player: no
# Gil, no release-to-release wording, no version numbers outside the Saves
# sections, none of the project's internal words, Bolt and Pearl, and a place
# beside a boss's first mention in a section.  The selftest adds a line that
# breaks each rule.
check("player_text",
      "python3 tools/check_player_text.py --selftest && python3 tools/check_player_text.py",
      ["tools/check_player_text.py", "docs/PLAYING.md", "README.md", "tools/manual/manual.html",
       "ff6/src/text/dlg1_en.json"])
check("spell_grants",
      "python3 tools/check_spell_grants.py --selftest"
      " && python3 tools/check_spell_grants.py",
      ["tools/check_spell_grants.py", "ff6/src/battle/ot6_boost.asm",
       "ff6/include/const.inc", "ff6/src/text/genju_name_en.json",
       "ff6/src/text/magic_name_en.json", "docs/design/kits.md",
       "docs/design/magicite.md", "docs/design/magicite-tube-six.md",
       copy_if_changed_from("build/ot6.sfc")])
# #328: the esper ladder (Ot6LadderTbl) and its menu labels (Ot6RungLabelTbl)
# are docs/design/esper-rework.md's table, parsed from the doc (relic effects
# by the ItemProp bytes of the relic each cell names); the selftest's mutants
# move one rung's bit, stat and label in the ROM and two cells in the doc.
# The esper page's help lines (DESC) are checked too: a description for every
# label, one line within the help window's width (FontWidth), one effect a
# label; the mutants move a rung's line in the ROM and drop or widen one.
check("esper_ladder",
      "python3 tools/esper_ladder.py --selftest"
      " && python3 tools/esper_ladder.py",
      ["tools/esper_ladder.py", "docs/design/esper-rework.md", "ff6/src/menu/item_prop_en.dat",
       "ff6/src/text/item_name_en.json", "ff6/src/gfx/font_gfx.asm", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc")])
# #549: the field Treasure Hunter and Painter pages' help lines
# (tools/kit_pages.py): sixteen a page, each within the help window (the
# esper page's font rule; a second line clear of the page's title box), a
# locked line naming the level Ot6PaintRowTbl teaches at, and the ROM's lines
# the table's; the selftest's mutants move a ROM line and break the table.
# #563: and the Rune Knight page's eleven (Celes's rows by id, in
# Ot6RuneName's order; a boost promised on OT6_RUNE_LINES elements).
check("kit_pages",
      "python3 tools/kit_pages.py --selftest",
      ["tools/kit_pages.py", "tools/esper_ladder.py", "ff6/src/battle/ot6_paint.asm",
       "ff6/src/battle/ot6_rune.asm",
       "ff6/src/gfx/font_gfx.asm", "ff6/rom/ff6-en.dbg", copy_if_changed_from("build/ot6.sfc")])
# #547: item descriptions fit the help window in pixels (FontWidth, the
# esper page's rule) and battle command names fit their windows' seven
# cells (the Fake Mustache's line names Painter; Relm's command is Painter);
# the selftest widens a line and lengthens a name.
check("text_widths",
      "python3 tools/check_text_widths.py --selftest && python3 tools/check_text_widths.py",
      ["tools/check_text_widths.py", "tools/esper_ladder.py", "ff6/src/text/item_desc_en.json",
       "ff6/src/text/item_name_en.json", "ff6/src/text/battle_cmd_name_en.json", "ff6/src/gfx/font_gfx.asm"])
# #561 (wt/v052-tg-wob3): the monster dialogue moved into its own segment (bank $cf's fill); every line must read
# back from the built ROM through its pointer table as the json writes it, the way GfxCmd_10 reads it; the
# selftest moves a pointer, changes a byte and reads vanilla's old table address.
check("monster_dlg",
      "python3 tools/check_monster_dlg.py --selftest && python3 tools/check_monster_dlg.py",
      ["tools/check_monster_dlg.py", "ff6/src/text/monster_dlg_en.json", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc")] + glob("tools/romtools/*.py", "ff6") + glob("tools/char_table/*.json", "ff6"))
# #561 (wt/v052-tg-wob3): every body with a row in Ot6FuseTbl is immune to Berserk, and to Mute where its announced
# move costs MP (the boss contract: no status loses an announced move), and has shields, without which neither its "!"
# nor a break exists (#569); the selftest restores two vanilla bytes and takes a body's shields away.
check("fuse_immune",
      "python3 tools/check_fuse_immune.py --selftest && python3 tools/check_fuse_immune.py",
      ["tools/check_fuse_immune.py", "tools/check_shield_rows.py", "tools/ot6_class.py",
       "ff6/src/battle/ot6_hud.asm", "ff6/src/battle/ot6_class.asm", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc")])
# #550: the condensed numeral digits are generated; the checked-in .inc must
# be what tools/numeral_font.py writes.
check("numeral_font", "python3 tools/numeral_font.py",
      ["tools/numeral_font.py", "ff6/src/battle/ot6_numeral_font.inc"])
# #292/#397: the HUD's shield-count tiles are generated (counts 1-9 from the
# battle font's numerals); the checked-in .inc must be what the generator
# writes.
check("effect_rows", "python3 ff6/tools/gen_effect_rows.py --check",
      ["ff6/tools/gen_effect_rows.py", "ff6/src/battle/ot6_effect_rows.inc", "build/ot6.sfc",
       "ff6/rom/ff6-en.dbg"])
check("shield_glyphs", "python3 ff6/tools/gen_shield_glyphs.py --check",
      ["ff6/tools/gen_shield_glyphs.py", "ff6/src/battle/ot6_shield_glyphs.inc",
       "ff6/src/gfx/small_font_en.2bpp"])
check("encounters_selftest", "python3 tools/audit_encounters.py --selftest",
      ["tools/audit_encounters.py"])
check("chestvis_selftest", "python3 tools/chest_visibility.py --selftest",
      ["tools/chest_visibility.py"])
check("state_writes",
      "python3 tools/check_state_writes.py --selftest"
      " && python3 tools/check_state_writes.py",
      ["tools/check_state_writes.py", "tools/state_write_waivers.txt"]
      + test_luas)
check("playthrough_honest",
      "python3 tools/check_playthrough_honest.py --selftest"
      " && python3 tools/check_playthrough_honest.py",
      ["tools/check_playthrough_honest.py"] + test_luas)
check("test_registration",
      "python3 tools/check_test_registration.py --selftest"
      " && python3 tools/check_test_registration.py",
      ["tools/check_test_registration.py"] + test_luas)
# the run-log audits' parsers (#154, #175): the report itself is a listing,
# not a gate, but the line shapes it reads are asserted here
check("audit_fenix_selftest",
      "python3 tools/audit_boost.py --selftest"
      " && python3 tools/audit_fenix.py --selftest"
      " && python3 tools/audit_zombie_touches.py --selftest",
      ["tools/audit_boost.py", "tools/audit_fenix.py", "tools/audit_zombie_touches.py",
       "tools/tests/savestate_graph.py"])
# The retention step (#222): evidence a merge message or a design doc
# quotes must outlive the worktree it was produced in, so the copy's
# filter, its idempotence and its refusal to clobber are checked here.
check("retain_evidence_selftest",
      "python3 tools/retain_evidence.py --selftest",
      ["tools/retain_evidence.py"])
# The leveling plan's instrument (#497): the line's legs, levels and bench,
# read from build/states; the selftest pins the log shapes it counts and
# reads the twelve seated at the tower's boot from a tracked checkpoint.
check("route_levels_selftest",
      "python3 tools/route_levels.py --selftest",
      ["tools/route_levels.py", "tools/roster.py", "tools/savestate_party.py",
       "tools/tests/savestate_graph.py",
       "tools/tests/checkpoints/wor-kt-factory-v1/wor-kt-factory.sram"])
check("ninja_py_selftest", "python3 tools/tests/lib/savestate_ninja.py --selftest",
      ["tools/tests/lib/savestate_ninja.py"])
check("ninja_sh_selftest", "sh tools/tests/lib/savestate_ninja_selftest.sh",
      ["tools/tests/lib/savestate_ninja_selftest.sh",
       "tools/tests/lib/savestate_ninja.py",
       "tools/tests/lib/savestate_stamp.sh",
       "tools/tests/lib/lua_fingerprint.py", "tools/build/rom_version.py"])
check("stamp_selftest", "sh tools/tests/lib/savestate_stamp_selftest.sh",
      ["tools/tests/lib/savestate_stamp_selftest.sh",
       "tools/tests/lib/savestate_stamp.sh",
       "tools/tests/lib/lua_fingerprint.py", "tools/build/rom_version.py"])
check("runner_isolation", "sh tools/tests/lib/runner_isolation_selftest.sh",
      ["tools/tests/lib/runner_isolation_selftest.sh", "tools/tests/run.sh"])
check("shared_emulator", "sh tools/tests/lib/shared_emulator_selftest.sh",
      ["tools/tests/lib/shared_emulator_selftest.sh", "tools/tests/run.sh"])
check("power_scheduling", "python3 tools/stream/power_scheduling_selftest.py",
      ["tools/stream/power_scheduling_selftest.py", "tools/stream/placement.py",
       "tools/tests/lib/power_source.py", "tools/tests/lib/emu_slot.py"])
checkpoint_files = glob("tools/tests/checkpoints/*/manifest.json") \
    + glob("tools/tests/checkpoints/*/*.sram")
# #218: every checkpoint validates, and every line says which save its
# battery holds.  A manifest that declares `saved` is refused when the
# payload holds a different one -- the check that was missing when two
# checkpoints shipped holding the Kolts summit save.
check("checkpoint_saves", "sh tools/tests/lib/checkpoint_saves.sh",
      ["tools/tests/lib/checkpoint_saves.sh",
       "tools/tests/lib/sram_checkpoint.py"] + checkpoint_files)
check("checkpoint_drift_selftest",
      "python3 tools/tests/lib/checkpoint_drift.py --selftest",
      ["tools/tests/lib/checkpoint_drift.py", "tools/tests/lib/sram_checkpoint.py",
       "tools/tests/lib/savestate_ninja.py", sn.GRAPH])
# #480: the tool that states a landing's replay scope, pinned on known answers
check("downstream_selftest",
      "python3 tools/tests/lib/downstream.py --selftest",
      ["tools/tests/lib/downstream.py", "tools/tests/lib/savestate_ninja.py",
       sn.GRAPH, "configure.py"] + glob("tools/tests/*.lua"))
# #354: every tracked checkpoint is captured by a run on the graph, so
# `ninja release`'s drift gate compares it, and every save a suite Continues
# is one; the rest are the graph's NOT_GATED, each with its reason.
suite_checkpoints = sorted({m for env in TEST_ENV.values() for m in re.findall(
    r"OT6_SRAM_CHECKPOINT=build/checkpoints/(\S+)", env)})
check("checkpoint_coverage",
      "python3 tools/tests/lib/savestate_ninja.py --coverage --booted "
      + " ".join(suite_checkpoints),
      ["tools/tests/lib/savestate_ninja.py", sn.GRAPH, "configure.py"]
      + glob("tools/tests/checkpoints/*/manifest.json"),
      desc="every booted checkpoint is in the drift gate")
check("checkpoint_negatives", "nice sh tools/tests/lib/checkpoint_negatives.sh",
      ["tools/tests/lib/checkpoint_negatives.sh", "tools/tests/run.sh",
       copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR)]
      + LIBS + checkpoint_files)
# the segment runner's negative control (#178, #200): a contract failure
# fails on attempt 1 of 3 with no replay -- a red run a suite cannot expect
check("retry_negative", "nice sh tools/tests/lib/retry_negative.sh",
      ["tools/tests/lib/retry_negative.sh", "tools/tests/run.sh",
       "tools/tests/lib/compose.py",
       copy_if_changed_from("tools/tests/lib/retry_negative.lua"),
       copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR)]
      + [copy_if_changed_from(h) for h in LIBS])
# the callback-error negative control (#438): an assertEq inside a memory
# callback fails the run (Mesen swallows the error itself)
# the stall watch's negative controls: a paused emulator and a game parked
# in the field menu are each killed as a stall (docs/TOOLING.md "The run's
# heartbeat")
check("stall_negative", "nice sh tools/tests/lib/stall_negative.sh",
      ["tools/tests/lib/stall_negative.sh", "tools/tests/run.sh",
       "tools/tests/lib/compose.py",
       copy_if_changed_from("tools/tests/lib/stall_hang_negative.lua"),
       copy_if_changed_from("tools/tests/lib/stall_menu_negative.lua"),
       copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR)]
      + [copy_if_changed_from(h) for h in LIBS]
      + sn.capture_inputs(ROOT, "wor-owzer-v1"))
# OT6_COVERAGE (lib/ot6.lua coverageFlush): a coverage run writes its
# executed-code bitmap, and the switch changes nothing the game sees
check("coverage_selftest", "nice sh tools/tests/lib/coverage_selftest.sh",
      ["tools/tests/lib/coverage_selftest.sh", "tools/tests/run.sh",
       "tools/tests/lib/compose.py",
       copy_if_changed_from("tools/tests/lib/coverage_selftest.lua"),
       copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR)]
      + [copy_if_changed_from(h) for h in LIBS])
check("callback_negative", "nice sh tools/tests/lib/callback_negative.sh",
      ["tools/tests/lib/callback_negative.sh", "tools/tests/run.sh",
       "tools/tests/lib/compose.py",
       copy_if_changed_from("tools/tests/lib/callback_negative.lua"),
       copy_if_changed_from("build/ot6.sfc"), copy_if_changed_from(sn.EMULATOR)]
      + [copy_if_changed_from(h) for h in LIBS])
# #309: every instrument left in tools/tests (`-- @manual`) composes and
# starts (docs/TESTING.md "Scripts that stay in the tree").
# an instrument Continues a checkpoint by H.bootCheckpoint, or by its own
# boot declared with a `-- @checkpoint <key>` line
BOOT_CHECKPOINT = re.compile(r'H\.bootCheckpoint\("([^"]+)"|^-- @checkpoint\s+(\S+)', re.M)


# an instrument that Continues a checkpoint (H.bootCheckpoint) runs on the
# capture the graph's own run saved, as a suite does (check_instruments.py
# hands it OT6_SRAM_CHECKPOINT)
def checkpoint_deps(lua_path):
    deps = []
    for key in sorted(set([a or b for a, b in BOOT_CHECKPOINT.findall((ROOT / lua_path).read_text(errors="replace"))])):
        if key not in captures:
            sys.exit(f"configure.py: {lua_path} Continues {key}, which no run on the savestate graph saves")
        deps += sn.capture_inputs(ROOT, key)
    return deps


def splice_hosts(lua_path):
    m = re.search(r"^-- @manual\s+splice:\s*(\S+)", (ROOT / lua_path).read_text(errors="replace"), re.M)
    return [m.group(1)] if m else []


instruments = [f for f in glob("tools/tests/*.lua")
               if re.search(r"^-- @manual", (ROOT / f).read_text(errors="replace"), re.M)]
check("instruments", "nice python3 tools/check_instruments.py",
      ["tools/check_instruments.py", copy_if_changed_from("build/ot6.sfc"),
       copy_if_changed_from(sn.EMULATOR)]
      + [copy_if_changed_from(f) for f in instruments] + HARNESS
      + [copy_if_changed_from(h) for h in LIBS]
      + [d for f in instruments for d in fixture_deps(f) + checkpoint_deps(f)]
      # a spliced instrument (`-- @manual splice: <host>`) runs inside its host
      + [x for f in instruments for h in splice_hosts(f)
         for x in [copy_if_changed_from(h)] + fixture_deps(h)])
# The verdict depends on the ROM (a stamp records the ROM it was captured
# on), on the generators (their own sigs), and -- for the drift note, and
# for any stamp still on the conservative pre-ROM-identity rule -- on the
# lib halves, all through the same copy_if_changed edges the generate and suite edges
# use, so the check re-runs exactly when its answer can move.
check("check_states", "python3 tools/tests/lib/compose.py --check-states",
      ["tools/tests/lib/compose.py", "tools/tests/lib/savestate_stamp.sh",
       "tools/tests/lib/lua_fingerprint.py", "tools/build/rom_version.py",
       sn.GRAPH, copy_if_changed_from("build/ot6.sfc")]
      + [copy_if_changed_from(f"tools/tests/{e['gen']}.lua") for e in states if e.get("gen")]
      + [copy_if_changed_from(h) for h in LIBS] + all_stamps)

# the four fixture audits: real inputs replace the old make-level stamp.
# They read the saves the legs Continue: the captures, not the tracked
# copies (tools/savestate_party.py checkpoint_payloads).
capture_files = sorted(p for paths in captures.values() for p in paths
                       if not p.endswith(".record"))
AUDIT_COMMON = all_stamps + capture_files + checkpoint_files
# #335: every checkpoint's learned spells against the grant sources the
# built ROM has (no tier, nothing unsourced), and its control (one
# unsourced spell planted in memory must read BAD in every checkpoint).
# It reads the saves the legs Continue, the captures
# (savestate_party.checkpoint_payloads), as the audits do.
check("spells_all",
      "python3 tools/spells_all.py --control && python3 tools/spells_all.py",
      ["tools/spells_all.py", "tools/check_spell_grants.py",
       "tools/savestate_party.py", "ff6/rom/ff6-en.dbg",
       copy_if_changed_from("build/ot6.sfc")] + capture_files)
check("audit_equipment", "python3 tools/audit_equipment.py",
      ["tools/audit_equipment.py"] + AUDIT_COMMON)
check("check_mog_gear", "python3 tools/check_mog_gear.py",
      ["tools/check_mog_gear.py", "build/states/moogle_cleared.mss"])
check("audit_party_hp",
      "python3 tools/audit_party_hp.py --selftest"
      " && python3 tools/audit_party_hp.py",
      ["tools/audit_party_hp.py"] + AUDIT_COMMON)
check("audit_supplies",
      "python3 tools/audit_supplies.py --selftest"
      " && python3 tools/audit_supplies.py",
      ["tools/audit_supplies.py"] + AUDIT_COMMON)
check("audit_chests",
      "python3 tools/audit_chests.py --selftest"
      " && python3 tools/audit_chests.py",
      ["tools/audit_chests.py", "tools/chests_opened.txt",
       "ff6/src/field/trigger/treasure_prop.dat"] + AUDIT_COMMON)

# ---------------------------------------------------------------- release --
rel_dir = f"build/release/ot6-v{VERSION}"
notes = f"docs/release-notes-v{VERSION}.md"

qual_before_release = len(qual)
check("release_branch",
      f"git show-ref --verify --quiet refs/heads/release/v{VERSION}"
      f" || {{ echo 'ERROR: no release/v{VERSION} branch -- cut it first:"
      f" git branch release/v{VERSION}'; exit 1; }}",
      ["VERSION"], desc=f"release/v{VERSION} branch exists")

# The release preflight is not qualification: bare `ninja`
# runs every qualifier on pushed main before the release commit (VERSION,
# notes) exists; `ninja release` (the zip) still requires it.
release_pre = qual[qual_before_release:]
del qual[qual_before_release:]
# The drift gate is a release preflight: every tracked checkpoint (every
# one the graph captures, checkpoint_coverage above) must be the save the
# graph's play makes today, byte for byte (checkpoint_drift.py: levels,
# gear, gil, the bag, story switches).  Nothing in the graph boots a
# tracked checkpoint, so the fix for a drifted one, `checkpoint_drift.py
# --recut`, replays nothing: commit it and run `ninja release` again.
if captures:
    tracked = [a for key in sorted(captures)
               for a in sn.checkpoint_inputs(ROOT, key)]
    out = "build/checks/checkpoint_drift.ok"
    # ...and every capture must be today's: made on this ROM, by today's
    # generator, from a boot that is itself current (the producer's stamp,
    # or a cutter's record).  The lib halves are provenance here as
    # everywhere in the graph (#363): a lib-only edit replays nothing and
    # does not stale a capture.
    w.edge([out], "sh",
           implicit=["tools/tests/lib/checkpoint_drift.py",
                     "tools/tests/lib/sram_checkpoint.py",
                     "tools/tests/lib/savestate_stamp.sh",
                     "tools/tests/lib/lua_fingerprint.py",
                     "tools/tests/lib/compose.py",
                     "tools/tests/lib/savestate_ninja.py", sn.GRAPH,
                     "build/ot6.sfc"] + all_stamps
           + [p for key in sorted(captures) for p in captures[key]] + tracked,
           cmd="python3 tools/tests/lib/checkpoint_drift.py --strict "
               + " ".join(sorted(captures))
               + f" && mkdir -p build/checks && touch {out}",
           desc="tracked checkpoints are today's play")
    release_pre.append(out)

# #363 review B1: the play a release ships was played under the release's
# library.  Lib edits replay nothing during a cycle (provenance drift), so
# nothing else bounds how old the library that played the line is; the
# release does.  A DRIFT stamp fails this by name; the remedy is a
# tools/tests/replay.txt bump, one replay of the line.
out = "build/checks/play_current.ok"
w.edge([out], "sh",
       implicit=["tools/tests/lib/compose.py", "tools/tests/lib/savestate_stamp.sh",
                 "tools/tests/lib/lua_fingerprint.py", sn.GRAPH, "build/ot6.sfc"]
       + LIBS + all_stamps,
       cmd=f"python3 tools/tests/lib/compose.py --play-current"
           f" && mkdir -p build/checks && touch {out}",
       desc="every state was played under this tree's library")
release_pre.append(out)

bps = f"{rel_dir}/{BASE[:-len('.sfc')]}.bps"
w.edge([bps], "sh", [BASE, "build/ot6.sfc"], implicit=qual + release_pre,
       cmd=f'mkdir -p "{rel_dir}" && tools/bin/flips --create --bps'
           f' "{BASE}" build/ot6.sfc "{bps}"',
       desc=f"bps patch v{VERSION}")
# (the notes' save line names the oldest golden saves, never a layout: #389)
w.edge([f"{rel_dir}/RELEASE_NOTES.md"], "sh", [notes, "VERSION"],
       implicit=["tools/golden_saves.py", "tools/tests/golden-saves/MANIFEST.json"],
       cmd=f'python3 tools/golden_saves.py notes "{notes}" && '
           f'mkdir -p "{rel_dir}" && cp "{notes}" "{rel_dir}/RELEASE_NOTES.md"',
       desc="release notes")
# saves/: every tracked checkpoint's battery save, named in story order,
# and a README (tools/release_saves.py).  Staged without qualification;
# the zip still needs it.
saves_readme = f"{rel_dir}/saves/README.txt"
saves_inputs = ["tools/release_saves.py", "tools/tests/lib/sram_checkpoint.py",
                "tools/tests/lib/savestate_ninja.py", sn.GRAPH] + \
    [p for m in glob("tools/tests/checkpoints/*/manifest.json")
     if not Path(m).parent.name.startswith("negative")
     for p in sn.checkpoint_inputs(ROOT, Path(m).parent.name)]
read_deps.add("tools/tests/checkpoints")   # a new checkpoint re-runs this
w.edge([saves_readme], "sh", implicit=saves_inputs,
       cmd=f'python3 tools/release_saves.py stage "{rel_dir}"',
       desc="release saves")
release_zip = f"build/release/ot6-v{VERSION}.zip"
w.edge([release_zip], "sh",
       [bps, f"{rel_dir}/RELEASE_NOTES.md", saves_readme,
        "docs/manual/ot6-manual.pdf", "build/checks/manual_pdf.ok"],
       cmd=f'rm -f "{release_zip}" && cd build/release &&'
           f' zip -q -j "ot6-v{VERSION}.zip" "ot6-v{VERSION}/{BASE[:-4]}.bps"'
           f' "ot6-v{VERSION}/RELEASE_NOTES.md"'
           # the instruction booklet (#391; owner, 2026-11-15: in every release)
           f' ../../docs/manual/ot6-manual.pdf'
           f' && cd "ot6-v{VERSION}" && zip -q -D "../ot6-v{VERSION}.zip"'
           f' saves/*.srm saves/README.txt',
       desc=f"release zip v{VERSION}")
w.edge(["build/checks/release_saves.ok"], "sh", [release_zip],
       implicit=saves_inputs,
       cmd=f'python3 tools/release_saves.py check "{release_zip}"'
           f' && touch build/checks/release_saves.ok',
       desc="release zip holds every tracked checkpoint's save")

# The OT6 Patcher APK (android/, docs/TOOLING.md "Android patcher"): carries
# the patch and writes the patched ROM on the player's device.  Only `ninja
# release` (or an explicit path) builds it, so bare `ninja` never needs the
# JDK, the Android SDK or the signing key; the scripts say what is missing.
#
# The APK carries build/android/ot6.bps, made by the release patch's own
# flips command from the same inputs, so the APK, the host check and the
# signing checks run without qualification
# (`ninja build/release/ot6-vX.Y.apk build/checks/android_apk.ok`); the
# release itself also requires android_apk_release.ok, which compares that
# patch with the qualified release .bps byte for byte.
android_bps = "build/android/ot6.bps"
w.edge([android_bps], "sh", [BASE, "build/ot6.sfc"],
       cmd=f'mkdir -p build/android && tools/bin/flips --create --bps'
           f' "{BASE}" build/ot6.sfc {android_bps} >/dev/null',
       desc="bps patch for the android apk")
w.edge(["build/checks/android_bps.ok"], "sh", [BASE, android_bps, "build/ot6.sfc"],
       implicit=["tools/android/bps_check.sh", "tools/android/env.sh",
                 "android/src/io/github/mtklein/ot6patcher/Bps.java",
                 "android/src/io/github/mtklein/ot6patcher/RomScan.java",
                 "android/src/io/github/mtklein/ot6patcher/Freshness.java",
                 "android/test/BpsTest.java"],
       cmd=f'tools/android/bps_check.sh "{BASE}" {android_bps} build/ot6.sfc'
           f' && mkdir -p build/checks && touch build/checks/android_bps.ok',
       desc="android BPS applier on the JVM")


apk_code = rom_version.apk_version_code(VERSION)
apk = f"build/release/ot6-v{VERSION}.apk"
apk_inputs = ["build/checks/android_bps.ok", "tools/android/build_apk.sh",
              "tools/android/env.sh", "android/AndroidManifest.xml"] \
    + glob("android/src/io/github/mtklein/ot6patcher/*.java") \
    + glob("android/res/*/*.xml")
w.edge([apk], "sh", [android_bps], implicit=apk_inputs,
       cmd=f'tools/android/build_apk.sh {android_bps} {VERSION} {apk_code} {apk}',
       desc=f"android apk v{VERSION}")
w.edge(["build/checks/android_apk.ok"], "sh", [apk, android_bps],
       implicit=["tools/android/verify_apk.sh", "tools/android/env.sh",
                 "android/release-cert.sha256"],
       cmd=f'tools/android/verify_apk.sh {apk} {VERSION} {apk_code} {android_bps}'
           f' && touch build/checks/android_apk.ok',
       desc=f"verify android apk v{VERSION}")
w.edge(["build/checks/android_apk_release.ok"], "sh", [android_bps, bps],
       cmd=f'cmp {android_bps} "{bps}"'
           f' && touch build/checks/android_apk_release.ok',
       desc=f"android apk carries the release patch v{VERSION}")

# ----------------------------------------------- copy_if_changed + regen ---
w()
for dep, src in sorted(copy_if_changed_edges.items()):
    w.edge([dep], sn.copy_rule(src, states), [src])
w()
w("rule configure")
w("  command = python3 configure.py")
w("  depfile = build/ninja/configure.d")
w("  deps = gcc")
w("  generator = 1")
w("  restat = 1")
w.edge(["build.ninja"], "configure",
       ["configure.py", sn.GRAPH, "tools/tests/lib/savestate_ninja.py",
        "VERSION", "tools/build/rom_version.py", "ff6/include/ot6_version.inc"])
w()
w.edge(["release"], "phony", [release_zip, "build/checks/release_saves.ok", apk,
                              "build/checks/android_apk.ok",
                              "build/checks/android_apk_release.ok"])
# `chain` is the one other alias: the play from power-on's last state
# moves whenever a cut or a leg is added, and this name does not.
if chain_end:
    w.edge(["chain"], "phony", [f"build/states/{chain_end}.mss.lua"])
# `quick`: every suite, each cut leg booted from its tracked checkpoint so
# a ROM-changing branch hears from its late suites early.  Not
# qualification, merge or release evidence (docs/TESTING.md); bare `ninja`
# and `release` never build it.
w.edge(["quick"], "phony", quick)
w("default " + " ".join(esc(p) for p in qual))
w()

# ------------------------------------------------------------------ write --
text = "\n".join(w.lines)
out = ROOT / "build.ninja"


def settle_dirs(text):
    """Make the first build settle in one pass (#426).  The depfile lists
    globbed directories, so adding a source file re-configures, but the
    build itself creates entries in some of them: an .lz beside its source,
    and a __pycache__ wherever a build step imports a module (Linux's
    Python writes it in-tree).  Each creation bumps the directory, and the
    next `ninja` re-configured for nothing.  Create those entries now,
    before the depfile's reference time: a missing output of this graph in
    a recorded directory as an empty file dated 1970 (still older than its
    inputs, so the edge runs and rewrites it in place), and an empty
    __pycache__ in a recorded directory that holds Python."""
    outs = set()
    for line in text.splitlines():
        if line.startswith("build "):
            head = line[len("build "):].replace("$ ", "\0").split(":", 1)[0]
            outs.update(o.replace("\0", " ") for o in head.split() if o != "|")
    dirs = {d for d in read_deps if (ROOT / d).is_dir()}
    for o in sorted(outs):
        p = ROOT / o
        if str(Path(o).parent) in dirs and not p.exists():
            p.touch()
            os.utime(p, (0, 0))
    for d in sorted(dirs):
        if any((ROOT / d).glob("*.py")):
            (ROOT / d / "__pycache__").mkdir(exist_ok=True)


settle_dirs(text)
(ROOT / "build/ninja").mkdir(parents=True, exist_ok=True)
dep_targets = " ".join(sorted(esc(d) for d in read_deps))
(ROOT / "build/ninja/configure.d").write_text(f"build.ninja: {dep_targets}\n")
if not (out.exists() and out.read_text() == text):
    out.write_text(text)
    n_tests = len(suite_tests)
    print(f"wrote build.ninja ({len(states)} states, {n_tests} suite tests, "
          f"{len(qual)} release qualifiers)")
