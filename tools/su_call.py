"""Cliente de línea de comandos para la extensión MCP de SketchUp (puerto 9876).

Para sesiones en que los agentes del proyecto no traen el servidor MCP `sketchup`
(Claude Code iniciado fuera de O:\\sketchup-studio). Habla el mismo protocolo que
sketchup-mcp2 0.3.1: marco de 4 bytes big-endian + JSON-RPC, `hello` y luego
`tools/call`.

Uso:
  python tools/su_call.py ruby  <archivo.rb>         # eval_ruby con el contenido del archivo
  python tools/su_call.py ruby  -e "<código ruby>"
  python tools/su_call.py info                       # get_model_info
  python tools/su_call.py shot  <salida.png> [preset] [max_size]   # get_viewport_screenshot
  python tools/su_call.py call  <tool> '<json args>'

Imprime el texto del resultado. Sale con código 1 si SketchUp devuelve error.
Las llamadas que escriben en el modelo no se reintentan.
"""
import base64
import json
import socket
import struct
import sys

HOST, PORT, TIMEOUT = "127.0.0.1", 9876, 300
CLIENT_VERSION = "0.3.1"


def _recv_exact(s, n):
    buf = b""
    while len(buf) < n:
        chunk = s.recv(n - len(buf))
        if not chunk:
            raise ConnectionError("SketchUp cerró la conexión")
        buf += chunk
    return buf


def _rpc(s, method, params, rid):
    body = json.dumps({"jsonrpc": "2.0", "method": method, "params": params, "id": rid}).encode("utf-8")
    s.sendall(struct.pack(">I", len(body)) + body)
    (length,) = struct.unpack(">I", _recv_exact(s, 4))
    return json.loads(_recv_exact(s, length))


def call(tool, args):
    with socket.create_connection((HOST, PORT), timeout=TIMEOUT) as s:
        s.settimeout(TIMEOUT)
        hello = _rpc(s, "hello", {"client_version": CLIENT_VERSION}, 0)
        if "error" in hello:
            raise RuntimeError(f"hello falló: {hello['error']}")
        return _rpc(s, "tools/call", {"name": tool, "arguments": args}, 1)


def _text(result):
    content = result.get("content") if isinstance(result, dict) else None
    if isinstance(content, list) and content and isinstance(content[0], dict) and "text" in content[0]:
        return content[0]["text"]
    return json.dumps(result, ensure_ascii=False)


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd = argv[1]
    if cmd == "ruby":
        code = argv[3] if argv[2] == "-e" else open(argv[2], encoding="utf-8").read()
        tool, args = "eval_ruby", {"code": code}
    elif cmd == "info":
        tool, args = "get_model_info", {}
    elif cmd == "shot":
        tool, args = "get_viewport_screenshot", {}
        if len(argv) > 3:
            args["view_preset"] = argv[3]
        if len(argv) > 4:
            args["max_size"] = int(argv[4])
    elif cmd == "call":
        tool, args = argv[2], json.loads(argv[3]) if len(argv) > 3 else {}
    else:
        print(__doc__)
        return 2
    resp = call(tool, args)
    if "error" in resp:
        e = resp["error"]
        sys.stdout.write(f"ERROR {e.get('code')}: {e.get('message')}\n{json.dumps(e.get('data'), ensure_ascii=False)}\n")
        return 1
    result = resp.get("result")
    if cmd == "shot":
        png = result.get("png_base64") if isinstance(result, dict) else None
        if png is None:
            # algunas versiones lo envuelven en content[0]
            png = json.loads(_text(result)).get("png_base64")
        with open(argv[2], "wb") as f:
            f.write(base64.b64decode(png))
        print(f"captura guardada en {argv[2]}")
        return 0
    sys.stdout.buffer.write((_text(result) + "\n").encode("utf-8"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
