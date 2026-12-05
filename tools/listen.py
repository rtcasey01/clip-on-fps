import socket, time

BOX_IP = "192.168.137.177"   # <-- the box's IP from the hotspot "Devices connected" list
PORT = 4210

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("0.0.0.0", PORT))
sock.settimeout(0.5)

print(f"Listening on {PORT}, saying hi to the box at {BOX_IP}... (Ctrl+C to stop)")
last_hi = 0
while True:
    # Every second, send a tiny "hi" to the box so the firewall treats its data as a reply
    if time.time() - last_hi > 1:
        sock.sendto(b"hi", (BOX_IP, PORT))
        last_hi = time.time()
    try:
        data, addr = sock.recvfrom(1024)
        print(addr, data.decode())
    except socket.timeout:
        pass