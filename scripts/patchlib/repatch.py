#!/usr/bin/env python3
"""
Self-contained Antigravity Manager region-check patcher.

Patches language_server.exe (Go binary) so hasValidAuth always returns true,
bypassing the "account not available in your location / ineligible" check.

Signatures are byte-level from open-antigravity-patcher (MIT). Works across
Antigravity updates because the instruction pattern is stable even as offsets
move. Creates a .agybak backup before writing. Idempotent.

Prints one of: ALREADY_PATCHED / PATCHED_OK / FAILED:<reason>
"""
import os
import re
import shutil
import sys

BAK_EXT = ".agybak"

# cmp byte[rax+8],0 ; je short  ->  mov byte[rax+8],1 ; nop*2  (x64)
SIG_X64 = re.compile(rb"\x80\x78\x08\x00\x74.\x48\x8b.\x24.\x48\x89.\x60", re.S)
PATCHED_X64 = re.compile(rb"\xc6\x40\x08\x01\x90\x90\x48\x8b.\x24.\x48\x89.\x60", re.S)
FIX_X64 = b"\xc6\x40\x08\x01\x90\x90"

# arm64: ldrb w3,[x0,#8]; tbz w3,#0 -> mov w3,#1; strb w3,[x0,#8]
TBZ_W3 = rb"[\x03\x23\x43\x63\x83\xa3\xc3\xe3]..\x36"
TOKEN_SETUP = rb"(?:....){1,2}\x03\x10\x06\xa9"
SIG_ARM = re.compile(rb"\x03\x20\x40\x39" + TBZ_W3 + TOKEN_SETUP, re.S)
PATCHED_ARM = re.compile(rb"\x23\x00\x80\x52\x03\x20\x00\x39" + TOKEN_SETUP, re.S)
FIX_ARM = b"\x23\x00\x80\x52\x03\x20\x00\x39"


def main():
    if len(sys.argv) < 2:
        print("FAILED:no path argument")
        return
    path = sys.argv[1]
    if not os.path.isfile(path):
        print("FAILED:file not found")
        return

    with open(path, "rb") as f:
        data = f.read()

    # Already patched?
    if PATCHED_X64.search(data) or PATCHED_ARM.search(data):
        print("ALREADY_PATCHED")
        return

    # Find the write offset + fix bytes
    write_offset = None
    fix = None
    m = SIG_X64.search(data)
    if m:
        if SIG_X64.search(data, m.end()):
            print("FAILED:signature not unique (unsupported version)")
            return
        write_offset = m.start()
        fix = FIX_X64
    else:
        m = SIG_ARM.search(data)
        if m:
            if SIG_ARM.search(data, m.end()):
                print("FAILED:arm signature not unique (unsupported version)")
                return
            write_offset = m.start()
            fix = FIX_ARM

    if write_offset is None or fix is None:
        print("FAILED:signature not found (unsupported/newer version)")
        return

    # Validate bounds
    if write_offset < 0 or write_offset + len(fix) > len(data):
        print("FAILED:patch out of bounds")
        return

    # Backup (refresh if stale)
    bak = path + BAK_EXT
    if not os.path.exists(bak):
        shutil.copy2(path, bak)

    new = bytearray(data)
    new[write_offset:write_offset + len(fix)] = fix
    try:
        with open(path, "wb") as f:
            f.write(new)
    except PermissionError:
        print("FAILED:permission denied (close Antigravity / run as admin)")
        return

    print("PATCHED_OK")


if __name__ == "__main__":
    main()
