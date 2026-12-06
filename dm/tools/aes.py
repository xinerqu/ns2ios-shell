"""Block-aligned AES through the platform's own AES, shared by archive readers.

macOS goes through CommonCrypto (CCCrypt) and Windows through CNG (bcrypt.dll); both are part of the OS, so no Python
package joins the tree for one cipher. The two are asked for the same thing: AES with no padding added or removed, and
no IV for ECB, a 16-byte IV for CBC. `encrypt` is here for the tests that have to build a ciphertext to read back.
"""
import ctypes
import os

_cc = None


def decrypt(key, data, iv=None):
    """AES ECB without an IV, CBC with a 16-byte IV; neither mode removes padding."""
    return _both(key, data, iv, False)


def encrypt(key, data, iv=None):
    """The same cipher the other way: ECB without an IV, CBC with a 16-byte IV, no padding added."""
    return _both(key, data, iv, True)


def _both(key, data, iv, enc):
    if len(key) not in (16, 24, 32) or len(data) % 16 or (iv is not None and len(iv) != 16):
        raise ValueError('invalid AES key, data or IV length')
    return _win(key, data, iv, enc) if os.name == 'nt' else _mac(key, data, iv, enc)


def _mac(key, data, iv, enc):
    global _cc
    if _cc is None:
        _cc = ctypes.CDLL('/usr/lib/libSystem.B.dylib').CCCrypt
        _cc.restype = ctypes.c_int32
        _cc.argtypes = [ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t,
                       ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t,
                       ctypes.POINTER(ctypes.c_size_t)]
    out, moved = ctypes.create_string_buffer(len(data)), ctypes.c_size_t()
    if _cc(0 if enc else 1, 0, 2 if iv is None else 0, key, len(key), iv, data, len(data), out, len(data),
           ctypes.byref(moved)):
        raise ValueError('CCCrypt failed')
    return out.raw[:moved.value]


_bc = None


def _bcrypt():
    """bcrypt.dll with the signatures its pointers need: without argtypes a 64-bit handle is truncated to 32 bits."""
    global _bc
    if _bc is None:
        from ctypes import wintypes as wt
        b = ctypes.WinDLL('bcrypt')
        H = ctypes.c_void_p
        b.BCryptOpenAlgorithmProvider.argtypes = [ctypes.POINTER(H), wt.LPCWSTR, wt.LPCWSTR, wt.ULONG]
        b.BCryptOpenAlgorithmProvider.restype = ctypes.c_long
        b.BCryptSetProperty.argtypes = [H, wt.LPCWSTR, ctypes.c_void_p, wt.ULONG, wt.ULONG]
        b.BCryptSetProperty.restype = ctypes.c_long
        b.BCryptGenerateSymmetricKey.argtypes = [H, ctypes.POINTER(H), ctypes.c_void_p, wt.ULONG,
                                                 ctypes.c_char_p, wt.ULONG, wt.ULONG]
        b.BCryptGenerateSymmetricKey.restype = ctypes.c_long
        b.BCryptDecrypt.argtypes = [H, ctypes.c_char_p, wt.ULONG, ctypes.c_void_p, ctypes.c_char_p, wt.ULONG,
                                    ctypes.c_char_p, wt.ULONG, ctypes.POINTER(wt.ULONG), wt.ULONG]
        b.BCryptDecrypt.restype = ctypes.c_long
        b.BCryptEncrypt.argtypes = [H, ctypes.c_char_p, wt.ULONG, ctypes.c_void_p, ctypes.c_char_p, wt.ULONG,
                                    ctypes.c_char_p, wt.ULONG, ctypes.POINTER(wt.ULONG), wt.ULONG]
        b.BCryptEncrypt.restype = ctypes.c_long
        b.BCryptDestroyKey.argtypes = [H]
        b.BCryptCloseAlgorithmProvider.argtypes = [H, wt.ULONG]
        _bc = b
    return _bc


def _ok(status, what):
    if status < 0:
        raise ValueError(f'{what} failed ({status & 0xffffffff:#010x})')


def _win(key, data, iv, enc):
    from ctypes import wintypes as wt
    b, alg, kh = _bcrypt(), ctypes.c_void_p(), ctypes.c_void_p()
    _ok(b.BCryptOpenAlgorithmProvider(ctypes.byref(alg), 'AES', None, 0), 'BCryptOpenAlgorithmProvider')
    try:
        mode = ctypes.create_unicode_buffer('ChainingModeECB' if iv is None else 'ChainingModeCBC')
        _ok(b.BCryptSetProperty(alg, 'ChainingMode', ctypes.cast(mode, ctypes.c_void_p),
                                ctypes.sizeof(mode), 0), 'BCryptSetProperty')
        _ok(b.BCryptGenerateSymmetricKey(alg, ctypes.byref(kh), None, 0, key, len(key), 0),
            'BCryptGenerateSymmetricKey')
        try:
            out, got = ctypes.create_string_buffer(len(data)), wt.ULONG()
            call, what = (b.BCryptEncrypt, 'BCryptEncrypt') if enc else (b.BCryptDecrypt, 'BCryptDecrypt')
            _ok(call(kh, data, len(data), None, iv, 16 if iv is not None else 0,
                     out, len(data), ctypes.byref(got), 0), what)
            if got.value != len(data):
                raise ValueError(f'{what} answered {got.value} bytes, not {len(data)}')
            return out.raw[:got.value]
        finally:
            b.BCryptDestroyKey(kh)
    finally:
        b.BCryptCloseAlgorithmProvider(alg, 0)
