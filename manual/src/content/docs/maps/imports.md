---
title: "Import GeoJSON and MBTiles"
description: "Add a map from a local file or direct HTTPS link, check attribution and troubleshoot unsupported files."
sidebar: { order: 3 }
---

Open **Map → Offline maps** and scroll below the saved areas. Choose **GeoJSON** for features such as meeting points, paths and boundaries, or **MBTiles** for a prepared raster map with its own cartography.

:::caution
Use a trusted source that permits offline storage. Keep its required attribution. A location file may contain private coordinates even when its filename looks harmless.
:::

## Import a GeoJSON file

1. Tap **Import GeoJSON** and choose the file in Android.
2. In **Save region**, check **Region name** and fill in **Map attribution**. Both fields are required. Use up to 60 characters for the name and 100 for the credit.
3. Tap **Save**. Find the new region under **Saved on this phone** and tap it to show it on the map.

![Save region dialog with fields for the region name and map attribution.](/screens/import.webp)

*Give the region a recognizable name and include the credit required by the map provider.*

### Try a single example pin

Save the following as a UTF-8 file named `meeting-point.geojson`. These are example coordinates. You can use **Practice pin** as the name and **Personal example** for the credit when testing this example.

```json
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "properties": { "name": "Meeting point" },
      "geometry": { "type": "Point", "coordinates": [77.5946, 12.9716] }
    }
  ]
}
```

GeoJSON uses **longitude, latitude** in WGS84 decimal degrees. The same point in Meshbase’s latitude-first coordinate display is `12.97160, 77.59460`. If a pin lands on the wrong continent, check the order before changing anything else.

### Download GeoJSON from a link

Tap **Import from link**. Paste the direct **HTTPS link**, provide the region name and attribution, then tap **Download**. Select the saved region from the list to open it.

The URL must return the GeoJSON itself. A web page, redirect, URL with embedded sign-in details or link containing a fragment (`#`) will fail. Meshbase does not retain the link or refresh the map from it later. Use **Import GeoJSON** if your provider requires a browser login.

### GeoJSON requirements

- Use a nonempty **FeatureCollection** containing points, line strings, polygon outlines or their multi-part equivalents. A standalone Feature, GeometryCollection or empty geometry will fail.
- Stay within ±180° longitude and about ±85.05113° latitude. Use at least two positions for a line. A polygon ring needs at least four positions, ending at the first position.
- Keep each file within **8 MiB**, **50,000 coordinates**, **500 pins** and **5,000 lines**. Split large datasets into separate regions before importing.
- A point’s optional `name` property can supply a label of up to 80 characters. To share a GPX track with Meshbase, use [Trails](/maps/trails-and-drawings/) instead.

## Import a raster MBTiles map

1. Tap **Import MBTiles**. Select a local MBTiles archive. Meshbase needs space for a temporary copy as well as the imported data.
2. Verify the region name and map attribution. Tap **Save**.
3. Follow the tile counter. **Cancel import** rolls back the unfinished region. Previously saved maps stay available.
4. Tap the region in the list. Zoom in if the map asks for a higher zoom level.

| Check | Accepted format |
| --- | --- |
| Archive | Up to 128 MiB with flat `metadata` and `tiles` tables. SQL views are unsupported. |
| Tile indexing | TMS rows, zoom levels 0–19. |
| Tile images | Single square PNG or JPEG images, 256 × 256 or 512 × 512 pixels. |
| Limits | At most 10,000 tiles, each up to 512 KiB. |

A vector MBTiles database cannot be used as a raster map. If the import succeeds but parts of the map are blank, check the source’s geographic coverage and zoom levels. Missing tiles stay blank while you use that region.

:::tip
Keep the source file until you have tested the region offline. Deleting the source file does not remove Meshbase’s imported copy. Use [Offline maps](/maps/offline-maps/) to manage that copy.
:::
