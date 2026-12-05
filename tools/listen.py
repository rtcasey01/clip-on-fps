import socket
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.bind(("0.0.0.0", 4210))
sock.settimeout(1.0)
print("Listening on 4210...")
while True:
    try:
        data, addr = sock.recvfrom(1024)
        print(addr, data.decode())
    except socket.timeout:
        pass