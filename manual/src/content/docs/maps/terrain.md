---
title: "Estimate line of sight with terrain"
description: "Use local SRTM elevation files to estimate whether terrain could obstruct a path between two antennas."
sidebar: { order: 7 }
---

**Experimental.** Open **Map → Field layers → Terrain profile**. This tool compares the straight line between two antenna tips with sampled ground elevations, accounting for Earth curvature. You supply the elevations. The estimate runs offline and does not transmit a radio test.

## Set the two antenna positions

![Terrain profile with Start and End coordinates, antenna heights and Add HGT tile](/screens/terrain.webp)

*Check both antenna heights before adding elevation tiles. The starting position is hidden here for privacy.*

1. Under **Start**, tap the pin icon to choose a node with a reported position, or enter decimal **Latitude, longitude** separated by a comma. Repeat under **End**.
2. Check both positions. A stored node location may be out of date. Use latitude first, even if your source file listed longitude first.
3. Set **Antenna above ground** for each end in metres. The initial value is 2 m. Enter the height above local ground, excluding the site’s elevation above sea level.

Positions must be 1 metre to 500 kilometres apart. Each antenna height can be 0–1,000 metres. For a roof installation, include the building height and the height of the antenna above the roof.

## Supply elevation tiles

The suggested filename below each valid coordinate identifies a one-degree grid tile by its southwest corner. Obtain uncompressed SRTM HGT files from a trusted provider. Keep the original names, such as `N12E077.hgt`.

1. Tap **Add HGT tile** and choose the unzipped file in Android.
2. Repeat for all required tiles, including any tiles crossed between the endpoints. The tool holds up to **four** tiles at once.
3. Check the grid size shown for each tile. Supported grids have 1,201 × 1,201 or 3,601 × 3,601 signed 16-bit, big-endian elevation samples in metres.
4. Tap **Estimate line of sight**.

The elevation files stay in memory for this visit. Leaving the tool clears them. A downloaded street map or imported MBTiles background does not supply elevation data to the estimator.

:::tip
Try **12.9716, 77.5946** and **12.9816, 77.6046** as example points. Both lie in `N12E077.hgt`. With a valid tile loaded, enter 2 m at both ends and run the estimate. Change one height to 6 m and run it again. Compare the reported lowest clearance and its distance from the start.
:::

## Read the result

The filled shape represents ground elevation. The line connects the antenna tips. The dot marks the lowest sampled clearance between the endpoints. Read the numeric clearance and distance from the start. The vertical scale is independent of the horizontal scale.

- **Possible terrain obstruction** means at least one interior sample touches or rises above the modeled line.
- **No sampled obstruction** means the line clears the sampled ground. A narrow ridge between samples can still matter.

Moving an endpoint, editing a height or changing the tiles invalidates the old result. Run the estimate again.

:::caution
The estimate excludes Fresnel clearance, refraction, antenna patterns, power and interference. A grid can also miss buildings, trees and small terrain features. For actual reception evidence, [record a coverage session](/maps/coverage/) or [trace a known path](/maps/layers-and-paths/).
:::

## If the profile cannot be calculated

- Check the file extension, original tile name and grid size. A compressed ZIP file must be extracted first.
- If Meshbase asks for another tile, add the named file. A path can cross a tile even if neither endpoint lies inside it.
- Missing coverage or a sampled elevation void (−32768) stops the estimate. Find a complete elevation source for the same area.
- If the path crosses more than four tiles, the tool cannot model it in one estimate. Shorter sections can help you inspect individual ridges, but they cannot establish end-to-end clearance.
