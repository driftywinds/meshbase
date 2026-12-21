# Coverage heatmap

Open **Map → Field layers → Coverage session** and save a recording.
Choose **Coverage heatmap** for the latest session, or tap a session
in the list to see individual observations on the main map.

- Switch between RSSI (received power in dBm) and SNR (signal-to-noise ratio in dB).
  The legend shows the colour scale. Values beyond either end use the end colour.
- Tap a cell to see arithmetic means of the logged readings, observation count,
  largest reported GPS uncertainty and last reception time.
- Select an older session to keep the same viewport and compare a cell with the
  latest session. Use **Fit session** to find a recording made elsewhere.

Cells are roughly 100 m on each side. A blank cell has no measurements.
Only received packets contribute, so this cannot show lost packets or predict
whether a future message will arrive. A location fix may fall in a neighbouring
cell when GPS accuracy is poor.

Calculations use local recordings. Live maps request tiles for the displayed
area. Open an offline region before viewing the heatmap to avoid live requests.
