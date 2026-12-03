import json, sys, math
from PIL import Image, ImageDraw, ImageFont

# usage: annotate.py hero.png hero_anchors.json hero_pos.json under.png cable.png out.png
HERO, HANC, HPOS, UNDER, CABLE, OUT = sys.argv[1:7]
F = "/usr/share/fonts/truetype/dejavu/"
def font(sz, bold=False): return ImageFont.truetype(F + ("DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"), sz)

T = {
  "title": "FleetPulse: in-vehicle hardware",
  "sub": "Logger module and OBD-II / J1939 bus adapter · 3D-printed enclosures (PETG/ASA) · about $50 per vehicle",
  "lte_ant": "LTE antenna · A7670E Cat-1\nfallback uplink to the server",
  "sma": "2 × SMA bulkhead: LTE + GPS",
  "gps": "Active GPS antenna (u-blox)",
  "led": "Status LED (RGB)",
  "btn": "Power / calibration button",
  "dip": "DIP switches: ignition, demo\n(under the snap-in cover)",
  "usb": "USB-C: service port\n(flashing, debug)",
  "pwr": "12–36 V vehicle supply\nGX12 locking connector → DC/DC 5 V",
  "tab": "M4 tabs: rigid mount\nfor the IMU",
  "logger": "LOGGER MODULE\nESP32-S3 · ICM-20948 IMU · GPS · LTE",
  "dA_plug": "J1962 (OBD-II) plug on the underside:\nbody lies flat under the dashboard",
  "dA_led": "Bus status LED",
  "adapter": "BUS ADAPTER\nESP32-S3 · SN65HVD230 CAN\npowered from OBD-II pin 16 via DC/DC",
  "m_title": "Bus adapter: two mounting options",
  "m_a": "A · Direct plug-in (main). The J1962 plug exits the underside, so the body\nlies flat along the panel: about 44 mm stick-out from the port face.",
  "m_b": "B · On a short cable. Small plug housing + 4-core cable with strain reliefs;\nthe module mounts with M4 tabs or a VHB pad wherever there is room.",
  "h1": "Logger module",
  "f1": ["Mounted rigidly to the body; calibrates its orientation itself",
         "(down = gravity, forward = first confident acceleration)",
         "Detects harsh braking, acceleration, cornering and impact (IMU, 100 Hz)",
         "Tracks trips by ignition and motion",
         "Builds a summary every second: accelerations, GPS, vehicle data",
         "Keeps records in PSRAM until the server confirms them",
         "Sends through the driver's phone; uses its own LTE when there is no phone",
         "Power: 12–36 V vehicle supply → DC/DC 5 V; USB-C for service only"],
  "h2": "Bus adapter",
  "f2": ["Plugs into the OBD-II port; powered from pin 16 (12 V) → DC/DC 5 V",
         "Reads the CAN bus through the ESP32-S3 TWAI controller + SN65HVD230",
         "OBD-II (cars, vans): mode 01 PIDs at 0.5–2 Hz, VIN over ISO-TP",
         "J1939 (trucks): EEC1, CCVS, fuel, DM1 fault codes, engine hours, VIN",
         "Sends VehicleData to the logger over BLE",
         "Wi-Fi web page for setup; protocol stored in NVS",
         "USB-C for service only (flashing, bench power)"],
  "h3": "Communication channels",
  "veh": "Vehicle ECUs", "ad": "Bus adapter", "lg": "Logger module", "ph": "Driver's phone\nFlutter app", "sv": "Server\nGo · TimescaleDB",
  "db": "Fleet dashboard", "svc": "Service client\nlaptop / phone",
  "c1": "CAN: OBD-II 500 kbit/s\nJ1939 250 kbit/s", "c2": "BLE\nVehicleData", "c3": "BLE\nsummaries, events", "c4": "HTTPS\nProtobuf",
  "c5": "LTE Cat-1 (A7670E, UART/PPP) → HTTPS · only when the phone is absent > 60 s", "c6": "Wi-Fi web page\n+ 2nd BLE link",
  "c7": "REST + WebSocket",
}

W = 2400; RH = 1500
hero = Image.open(HERO).convert("RGB"); sx = W / hero.width; hero = hero.resize((W, RH), Image.LANCZOS)
anc = {k: [v[0] * sx, v[1] * sx] for k, v in json.load(open(HANC)).items()}
POS = json.load(open(HPOS))
TOP = 150; MID_H = 950; BOT = 1120
img = Image.new("RGB", (W, TOP + RH + MID_H + BOT), (58, 64, 72))
img.paste(hero, (0, TOP))
d = ImageDraw.Draw(img, "RGBA")
ACC = (255, 176, 32); ACC2 = (64, 170, 255); TXT = (242, 245, 249); MUT = (196, 202, 210)
logo = Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "fp_logo.png")).resize((104, 104), Image.LANCZOS)
img.paste(logo, (52, 22), logo)
d.text((176, 28), T["title"], font=font(54, True), fill=TXT)
d.text((178, 96), T["sub"], font=font(28), fill=MUT)

def box(x, y, text, f, col, pad=14, fill=(46, 51, 58, 235)):
    bb = d.multiline_textbbox((x, y), text, font=f, spacing=6)
    r = (bb[0] - pad, bb[1] - pad, bb[2] + pad, bb[3] + pad)
    d.rounded_rectangle(r, radius=10, fill=fill, outline=col + (255,), width=2)
    d.multiline_text((x, y), text, font=f, fill=TXT, spacing=6)
    return r
def callout(text, a, off, col, f, leader=True):
    ax, ay = a[0], a[1] + TOP
    tw = d.multiline_textbbox((0, 0), text, font=f, spacing=6)
    w, hh = tw[2] - tw[0], tw[3] - tw[1]
    lx, ly = ax + off[0], ay + off[1]
    bx = lx - w if off[0] < 0 else lx
    by = ly - hh / 2
    bx = max(30, min(W - w - 30, bx)); by = max(TOP + 20, min(TOP + RH - hh - 20, by))
    r = box(bx, by, text, f, col)
    if leader:
        ex = r[2] if ax > r[2] else (r[0] if ax < r[0] else ax)
        ey = r[3] if ay > r[3] else (r[1] if ay < r[1] else (r[1] + r[3]) / 2)
        d.line([(ex, ey), (ax, ay)], fill=col + (255,), width=3)
        d.ellipse((ax - 9, ay - 9, ax + 9, ay + 9), outline=col + (255,), width=3, fill=(0, 0, 0, 120))

for k, off in POS["acc"].items(): callout(T[k], anc[k], off, ACC, font(27))
for k, off in POS["acc2"].items(): callout(T[k], anc[k], off, ACC2, font(27))
callout(T["logger"], anc["label"], POS["titles"]["logger"], ACC, font(34, True), False)
callout(T["adapter"], anc["dA_box"], POS["titles"]["adapter"], ACC2, font(34, True), False)

# ---------- mounting options row ----------
y0 = TOP + RH + 40
d.rectangle((60, y0, 68, y0 + 46), fill=ACC2)
d.text((84, y0), T["m_title"], font=font(38, True), fill=TXT)
tw = (W - 180) // 2; th = int(tw * 0.625)
for i, (src, cap) in enumerate([(UNDER, T["m_a"]), (CABLE, T["m_b"])]):
    x = 60 + i * (tw + 60); y = y0 + 70
    im = Image.open(src).convert("RGB").resize((tw, th), Image.LANCZOS)
    img.paste(im, (x, y))
    d.rounded_rectangle((x - 1, y - 1, x + tw + 1, y + th + 1), radius=6, outline=(110, 118, 128), width=2)
    d.multiline_text((x + 4, y + th + 18), cap, font=font(25), fill=TXT, spacing=6)

# ---------- functions ----------
y1 = TOP + RH + MID_H + 30
colw = (W - 180) // 2
for i, (h, items, col) in enumerate([(T["h1"], T["f1"], ACC), (T["h2"], T["f2"], ACC2)]):
    x = 60 + i * (colw + 60)
    d.rectangle((x, y1, x + 8, y1 + 46), fill=col)
    d.text((x + 24, y1), h, font=font(38, True), fill=TXT)
    yy = y1 + 66
    for it in items:
        cont = it.startswith("(")
        d.text((x + (52 if cont else 24), yy), ("" if cont else "•  ") + it, font=font(27), fill=MUT if cont else TXT)
        yy += 40

# ---------- channels ----------
y2 = y1 + 440
d.text((60, y2), T["h3"], font=font(38, True), fill=TXT)
by = y2 + 120; bh = 120
nodes = {"veh": (60, 300), "ad": (520, 300), "lg": (980, 330), "ph": (1460, 390), "sv": (2000, 340)}
cols = {"veh": MUT, "ad": ACC2, "lg": ACC, "ph": TXT, "sv": TXT}
rects = {}
for k, (x, w) in nodes.items():
    r = (x, by, x + w, by + bh); rects[k] = r
    d.rounded_rectangle(r, radius=14, fill=(74, 81, 91), outline=cols[k] + (255,), width=3)
    tb = d.multiline_textbbox((0, 0), T[k], font=font(28, True), spacing=4, align="center")
    d.multiline_text(((r[0] + r[2]) / 2 - (tb[2] - tb[0]) / 2, by + bh / 2 - (tb[3] - tb[1]) / 2), T[k], font=font(28, True),
                     fill=TXT, spacing=4, align="center")
def head(a, b, col):
    ang = math.atan2(b[1] - a[1], b[0] - a[0]); s = 18
    d.polygon([b, (b[0] - s * math.cos(ang - 0.4), b[1] - s * math.sin(ang - 0.4)),
               (b[0] - s * math.cos(ang + 0.4), b[1] - s * math.sin(ang + 0.4))], fill=col)
def arrow(p, q, col, both=False, dash=False, width=4):
    if dash:
        L = math.dist(p, q); n = int(L // 22)
        for i in range(0, n, 2):
            a = (p[0] + (q[0] - p[0]) * i / n, p[1] + (q[1] - p[1]) * i / n)
            b = (p[0] + (q[0] - p[0]) * (i + 1) / n, p[1] + (q[1] - p[1]) * (i + 1) / n)
            d.line([a, b], fill=col, width=width)
    else:
        d.line([p, q], fill=col, width=width)
    head(p, q, col)
    if both: head(q, p, col)
def lab(x, y, text, col=MUT, sz=24):
    tb = d.multiline_textbbox((0, 0), text, font=font(sz), spacing=4, align="center")
    d.multiline_text((x - (tb[2] - tb[0]) / 2, y), text, font=font(sz), fill=col, spacing=4, align="center")
mid = by + bh / 2
for a, b, key, col, both in [("veh", "ad", "c1", MUT, True), ("ad", "lg", "c2", ACC2, False), ("lg", "ph", "c3", ACC, False), ("ph", "sv", "c4", TXT, False)]:
    p = (rects[a][2] + 6, mid); q = (rects[b][0] - 6, mid)
    arrow(p, q, col, both)
    lab((p[0] + q[0]) / 2, by - 72, T[key], col)
lx = (rects["lg"][0] + rects["lg"][2]) / 2; sxx = (rects["sv"][0] + rects["sv"][2]) / 2 - 60; yb = by + bh + 70
d.line([(lx, by + bh + 6), (lx, yb)], fill=ACC, width=4)
arrow((lx, yb), (sxx, yb), ACC, dash=True)
d.line([(sxx, yb), (sxx, by + bh + 26)], fill=ACC, width=4)
d.polygon([(sxx, by + bh + 6), (sxx - 11, by + bh + 26), (sxx + 11, by + bh + 26)], fill=ACC)
lab((lx + sxx) / 2 - 90, yb + 14, T["c5"], ACC, 22)
ax_ = (rects["ad"][0] + rects["ad"][2]) / 2
sr = (ax_ - 170, by + bh + 150, ax_ + 170, by + bh + 250)
d.rounded_rectangle(sr, radius=14, fill=(74, 81, 91), outline=MUT + (255,), width=2)
lab(ax_, sr[1] + 16, T["svc"], TXT, 24)
arrow((ax_, by + bh + 8), (ax_, sr[1] - 6), MUT, both=True)
lab(ax_ - 260, by + bh + 50, T["c6"], MUT, 22)
dx = rects["sv"][2] - 50
dr = (rects["sv"][2] - 300, by + bh + 150, rects["sv"][2], by + bh + 250)
d.rounded_rectangle(dr, radius=14, fill=(74, 81, 91), outline=TXT + (255,), width=2)
lab((dr[0] + dr[2]) / 2, dr[1] + 32, T["db"], TXT, 26)
arrow((dx, by + bh + 8), (dx, dr[1] - 6), TXT)
lab(dx - 120, by + bh + 112, T["c7"], MUT, 20)
img.save(OUT, optimize=True)
print("saved", OUT, img.size)
