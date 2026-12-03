# Hace de motor del celular para probar el regulador: "B" = manda 30 MB lo más rápido posible;
# "E" = lee hasta que el cliente cierra su lado y responde cuántos bytes recibió (cierre a medias).
import socket, threading, sys
s = socket.socket(); s.bind(('127.0.0.1', 0)); s.listen(64); print(s.getsockname()[1], flush=True)
def atender(c):
    try:
        m = c.recv(1)
        if m == b'B':
            blk = b'x' * 65536
            for _ in range(480): c.sendall(blk)
        elif m == b'E':
            n = 0
            while True:
                d = c.recv(65536)
                if not d: break
                n += len(d)
            c.sendall(str(n).encode())
    except Exception: pass
    finally: c.close()
while True:
    c, _ = s.accept(); threading.Thread(target=atender, args=(c,), daemon=True).start()
