---
title: "Download an area and switch map sources"
description: "Save a map around the current center, choose its size and detail, check it offline and manage stored regions."
sidebar: { order: 2 }
---

Use **Map → Offline maps** to prepare an area while you have Internet access. The built-in download creates a simplified local map of the area. You can also [import GeoJSON or raster MBTiles](/maps/imports/) if you already have a suitable file.

## Save the area in view

1. Open **Map** and pan until your destination is in the center. A phone location fix is optional.
2. Tap **Offline maps**. Under **Download area**, check the center, estimated width, tile count and upper transfer estimate.
3. For a first download, leave **Medium area · Standard (z13)** selected and tap **Download this area**. Meshbase supplies the name and map credit.
4. Wait for the map to reopen. A successful built-in download selects the new area automatically. Check that the places you need are visible.

:::caution
Live maps request tiles from OpenStreetMap. The built-in download sends the requested tile coordinates to OpenFreeMap. **Choose on live map** also uses OpenStreetMap, even when the main map has a downloaded area selected. To work from your own data, [import a local file](/maps/imports/).
:::

## Adjust the area before downloading

![Offline maps with Medium area and Standard (z13) selected, options expanded and center coordinates hidden.](/screens/offline.webp)

*Check the estimated width again after changing the detail level.*

Expand the current area and detail row. **Choose on live map** shows the download grid. Pan or tap to move the center, use **Use current location** for a phone fix, or select **Enter manually**, enter latitude and longitude and tap **Apply**. Check the grid, then tap **Use this center**.

| Control | Choices | Effect |
| --- | --- | --- |
| **Area size** | Small, Medium, Large | Requests 1 × 1, 3 × 3 or 5 × 5 tiles at the selected level. |
| **Map detail** | Overview (z12), Standard (z13), Detailed (z14) | Higher detail covers less ground for the same number of tiles. Detailed can include building outlines and named points of interest. |

Read the updated width before confirming. It varies with latitude. With the same center and grid size, changing from Standard to Detailed roughly halves the width. The map’s current screen zoom does not determine the download size.

**Example:** For a walking route, start with Medium and Standard. If the far end is outside the grid, try Large or Overview. For a compact campsite, try Detailed and check whether the access road still fits. You can save separate areas and switch between them.

The largest grid requests up to 25 tiles plus metadata, with an upper transfer bound of 49.4 MB. The size under **Saved on this phone** describes stored map data. Dense areas can omit smaller features. There are no turn-by-turn directions.

## Choose Live or Downloaded

- **Live** resumes online tile requests for the Map tab.
- **Downloaded** selects your newest saved area. It is unavailable until you save at least one map.
- To use an older area, tap its name under **Saved on this phone**. Only the chosen area supplies the background. Other saved maps do not fill gaps automatically.

Meshbase remembers the selection across restarts. Panning beyond a downloaded area can leave a blank background with node or field markers still visible. Return to the area, select another saved map or switch to **Live**.

:::tip
Before leaving, turn off Wi-Fi and mobile data, reopen **Map** and check both ends of your route at the zoom levels you need. Leave Bluetooth available if that is how you connect to the companion.
:::

## Update, cancel or remove a download

There is no automatic refresh. Download a replacement when you need newer map data. Verify the new area before removing the old one.

- Use the cancel action during transfer to abandon a download.
- If an area is too large, reduce the detail or move the center. For a general download failure, check connectivity and free storage.
- To delete a map, first select another area or **Live**. Find the old area under **Saved on this phone**, tap its delete icon and confirm **Delete**. This removes Meshbase’s copy. Chat history and private waypoints are stored separately.
