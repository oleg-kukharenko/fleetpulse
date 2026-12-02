# ba_j1939req — J1939 request (PGN 59904) and its answer

`j1939req.{c,h}` is copied unchanged from the owner's BLE project
(`~/BLE/src/j1939req`, commit e99d7eb), where it was tested on the CANLOG
bench emulator (`ecu-sim`): single-frame answers, BAM, RTS/CTS (CTS and
EndOfMsgAck sent), NACK, T1/T2 time-outs. Portable C11, libc only: the
adapter feeds it frames and time and gives it a send callback
(`main/requests.c`). Transmission is off unless `requests.enabled` in
`config/bus_adapter.yaml`; PGNs are whitelisted there.
