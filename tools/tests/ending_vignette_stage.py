#!/usr/bin/env python3
# ending_vignette_stage.py -- for the ending_vignette instrument (tools/tests/ending_vignette.lua).
# Stage "never recruited" on a copy of the graph's wor-kt-plates-v1 capture (build/checkpoints/wor-kt-plates-v1, the
# battery gen_wor_kt_plates saved; the tracked copy only when no capture exists).  A declared state write for the
# ending lab, never route evidence (the coverage survey's ending gap 1, build/attempts/coverage-v064/REPORT.md
# section 7: the line recruits all fourteen, so no run plays a portrait vignette).
#
# The edit, in the save slot the manifest names: the recruited switches $02F0+c ($1EDE/$1EDF) cleared for GAU (11,
# $02FB) and UMARO (13, $02FD), the two members outside the line's three final parties, so the battery stays coherent
# with a play that never met them: neither stands in a party (party byte $1850+c low bits 0, asserted), and the
# party menus, the order menu and the ending all read $1EDE/$1EDF.  Their records, gear and the bag are left as they
# are (a never-met GAU or UMARO would hold nothing; the ending reads none of it).  MOG, SHADOW, STRAGO, RELM and GOGO
# stand in the final parties at this save, so clearing theirs would contradict the parties the battery holds: not
# staged (their vignettes are the same event shape, `portrait N` then a map, maps 210-213 and 182).
# The slot checksum is recomputed; the manifest names the edit in its provenance.
import hashlib, json, os, shutil, struct, sys

KEY = 'wor-kt-plates-v1'
src = 'build/checkpoints/' + KEY
if not os.path.exists(src + '/manifest.json'):
    src = 'tools/tests/checkpoints/' + KEY
dst = 'build/lab/ck/vignette/' + KEY
os.makedirs(dst, exist_ok=True)
m = json.load(open(src + '/manifest.json'))
d = bytearray(open(src + '/' + m['payload'], 'rb').read())
slot = m.get('saved', {}).get('slot', m.get('slot', 3))
base = 0xA00 * (slot - 1)                 # menu/save.asm SRAMSlotPtrs: $0000, $0A00, $1400


def a(addr):
    return base + addr - 0x1600


NAMES = ['TERRA', 'LOCKE', 'CYAN', 'SHADOW', 'EDGAR', 'SABIN', 'CELES', 'STRAGO', 'RELM', 'SETZER', 'MOG', 'GAU',
         'GOGO', 'UMARO']
STAGE = [11, 13]                          # GAU, UMARO


def recruited(c):
    return (d[a(0x1EDE + (c >> 3))] >> (c & 7)) & 1


print('source %s slot %d' % (src, slot))
for c, n in enumerate(NAMES):
    print('  %-6s recruited %d party %d' % (n, recruited(c), d[a(0x1850 + c)] & 7))
for c in STAGE:
    if d[a(0x1850 + c)] & 7:
        sys.exit('%s stands in party %d at %s: not a never-recruited member' % (NAMES[c], d[a(0x1850 + c)] & 7, KEY))
    if not recruited(c):
        sys.exit('%s already reads never recruited at %s' % (NAMES[c], KEY))
    d[a(0x1EDE + (c >> 3))] &= ~(1 << (c & 7)) & 0xFF
ck = sum(d[base:base + 0x9FE]) & 0xFFFF
if ck == 0:
    ck = 0xFFFF
d[base + 0x9FE:base + 0xA00] = struct.pack('<H', ck)
open(dst + '/' + m['payload'], 'wb').write(d)
prov = src + '/' + m['payload'] + '.provenance.json'
if os.path.exists(prov):
    shutil.copy(prov, dst + '/' + m['payload'] + '.provenance.json')
sha = hashlib.sha256(d).hexdigest()
m['sha256'] = sha
if isinstance(m.get('provenance'), dict):
    m['provenance']['payload_sha256'] = sha
    m['provenance']['staged'] = ('ending_vignette_stage.py: %s/%s with slot %d\'s recruited switches $02FB (GAU) and '
                                 '$02FD (UMARO) cleared; a declared state write for the ending lab, never route '
                                 'evidence' % (src, m['payload'], slot))
else:
    m['provenance'] = 'ending_vignette_stage.py lab copy of %s (GAU, UMARO never recruited)' % src
json.dump(m, open(dst + '/manifest.json', 'w'), indent=2)
print('staged', dst, sha, 'never recruited:', ', '.join(NAMES[c] for c in STAGE))
