"""Restore through Rift IPC without the Homebrew CLI's incompatible RON parser.

Transport reference: acsandmann/rift, crates/rift-client/src/lib.rs.
The running Rift instance reads and validates its own layout format.
"""
import argparse
import ctypes as c
import json
import os
from pathlib import Path
import struct
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('snapshot', type=Path)
args = parser.parse_args()
try:
    path = args.snapshot.expanduser().resolve(strict=True)
    if not path.is_file() or path.stat().st_size == 0:
        parser.error('snapshot must be a nonempty file')
except OSError as error:
    parser.error(str(error))

lib = c.CDLL('/usr/lib/libSystem.B.dylib')
u32 = c.c_uint32
lib.task_get_special_port.argtypes = [u32, c.c_int, c.POINTER(u32)]
lib.bootstrap_look_up.argtypes = [u32, c.c_char_p, c.POINTER(u32)]
lib.mach_port_allocate.argtypes = [u32, c.c_int, c.POINTER(u32)]
lib.mach_port_deallocate.argtypes = [u32, u32]
lib.mach_port_destroy.argtypes = [u32, u32]
lib.mach_msg.argtypes = [c.c_void_p, u32, u32, u32, u32, u32, u32]
task = u32.in_dll(lib, 'mach_task_self_').value
bootstrap = u32()
service = u32()
reply = u32()
request = {'execute_command': {'command': {'reactor': {'restore_layout': {
    'path': str(path), 'scope': 'space', 'source': 'saved_active_space',
}}}}}
payload = json.dumps(request, separators=(',', ':')).encode() + b'\0'
if len(payload) > 16384:
    sys.exit('Request too large')
try:
    code = lib.task_get_special_port(task, 4, c.byref(bootstrap))
    if code:
        sys.exit(f'task_get_special_port failed: {code:#x}')
    name = os.environ.get('RIFT_BS_NAME', 'git.acsandmann.rift').encode()
    code = lib.bootstrap_look_up(bootstrap.value, name, c.byref(service))
    if code:
        sys.exit(f'bootstrap_look_up failed: {code:#x}')
    code = lib.mach_port_allocate(task, 1, c.byref(reply))
    if code:
        sys.exit(f'mach_port_allocate failed: {code:#x}')
    size = 24 + len(payload)
    size = (size + 3) & ~3
    header = struct.pack('=6I', 19 | (20 << 8), size, service.value, reply.value, 0, reply.value)
    send = c.create_string_buffer(header + payload + b'\0' * (size - 24 - len(payload)))
    code = lib.mach_msg(send, 0x11, size, 0, 0, 10000, 0)
    if code:
        sys.exit(f'mach_msg send failed: {code:#x}')
    receive = c.create_string_buffer(2 * 1024 * 1024)
    code = lib.mach_msg(receive, 0x102, 0, len(receive), reply.value, 10000, 0)
    if code:
        sys.exit(f'mach_msg receive failed: {code:#x}')
    response_size = struct.unpack_from('=I', receive.raw, 4)[0]
    if not 24 < response_size <= len(receive):
        sys.exit(f'Invalid reply size: {response_size}')
    response = json.loads(receive.raw[24:response_size].split(b'\0', 1)[0])
    if response != {'data': 'Command executed successfully'}:
        sys.exit(f'Rift did not confirm restore: {json.dumps(response)}')
    print(f'Restored Rift layout from {path}')
finally:
    if reply.value:
        lib.mach_port_destroy(task, reply.value)
    if service.value:
        lib.mach_port_deallocate(task, service.value)
    if bootstrap.value:
        lib.mach_port_deallocate(task, bootstrap.value)
