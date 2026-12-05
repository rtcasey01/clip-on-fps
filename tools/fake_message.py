import json, socket, time, math

# Local host and port
ADDR = ("127.0.0.1", 4210)

# Create a socket
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

shots = 0
rc = 0

start = time.time()
last_shot = start

while True:
    t = time.time() - start
    rc = int(t // 10)
    yaw = math.radians(30) * math.sin(t)              
    q = [math.cos(yaw / 2), 0.0, 0.0, math.sin(yaw / 2)]  

    if time.time() - last_shot >= 1.0:               
        shots += 1
        last_shot = time.time()

    msg = {"p": 1, "q": q, "shots": shots, "rc": rc}
    sock.sendto(json.dumps(msg).encode(), ADDR)
    time.sleep(0.01)                                 