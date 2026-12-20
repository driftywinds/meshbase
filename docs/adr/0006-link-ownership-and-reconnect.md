# ADR-0006: the controller owns the link, including reconnect and retry

## Status

Accepted for v1.0.

## Context

The companion protocol requires one command at a time, a response timeout, a
link lock around the contact iterator, and reconnection with exponential backoff
after a drop (`docs/companion_protocol.md`, "Command Queue Management" and
"Connection Management"). The BLE stack can drop the link without warning, and
the app must distinguish that from an explicit disconnect.

The UI needs one owner that knows whether a send was accepted, acknowledged or
failed, and that can resume work after the link returns. Letting screens talk to
a transport directly would spread that state across features.

## Decision

`RadioController` is the only owner of a live session:

- `MeshcoreSession.done` (transport closed or session closed) drives link-loss
  handling; a generation counter makes late callbacks from old sessions inert;
- on loss the controller cancels timers, clears ACK/login state, stops the
  keepalive service, marks the model disconnected and reconnects to the
  remembered radio with 1, 2, 4, 8, 16 then 30 second backoff, each attempt
  capped at 25 seconds;
- an explicit `disconnect()` sets a manual flag and cancels the loop; a manual
  connect clears it;
- after a successful connect the controller sends direct messages still in
  `queued` state; `sent` messages are never replayed because they may already be
  on the air;
- a failed direct message is retried from the UI through the same send path with
  an incremented firmware attempt byte; above attempt 3 the 158-byte text limit
  is enforced. Attempts are persisted (store v4);
- a message composed while disconnected is stored immediately and stays
  `queued` until the next connect.

Command serialisation and the five-second response timeout stay in
`MeshcoreSession`; reconnect is an app concern and is not baked into the
protocol package.

## Consequences

- The app can be used offline: history and composed messages survive, and sends
  resume without user action.
- A radio that rejects a command leaves the message `failed`, which is honest;
  there is no automatic retransmission loop that could duplicate messages.
- Reconnect behaviour is tested with a scripted transport and a fake connector,
  not hardware; real BLE behaviour is part of the #8/#14 phone verification.
- A protocol-level timeout is treated as an unhealthy link rather than silently
  retried, because the host protocol has no request ids.

### Experimental manual links

A successful manual stream connection supersedes the remembered BLE address.
It uses the same single session and queue but does not start a BLE foreground
service or background reconnect. The user explicitly selects the endpoint.
