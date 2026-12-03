# ba_j1939req — J1939 request (PGN 59904) and its answer

`j1939req.{c,h}` comes unchanged from the author's earlier J1939 project,
where it was tested against a bench ECU emulator: single-frame answers, BAM, RTS/CTS (CTS and
EndOfMsgAck sent), NACK, T1/T2 time-outs. Portable C11, libc only: the
adapter feeds it frames and time and gives it a send callback
(`main/requests.c`). Transmission is off unless `requests.enabled` in
`config/bus_adapter.yaml`; PGNs are whitelisted there.
