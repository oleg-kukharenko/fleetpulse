# NMEA fixtures

Sentences in the format of each receiver's default output (NEO-6M: NMEA 2.3,
GPS only; NEO-M8N: NMEA 4.10, talker GN; NEO-M10: NMEA 4.11 with RMC
navStatus, GSA systemId, BeiDou/Galileo). Positions are relocated to the demo
centre (London) — never commit a real capture position. Checksums are valid;
`test_nmea.c` corrupts them where it needs bad input. Lines end with CR LF, as
on the wire.
