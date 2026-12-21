# Terrain profile · Experimental

Open **Map → Field layers → Terrain profile**. Tap a pin to use a node with
a reported position, or enter decimal latitude and longitude separated by a
comma. Check both positions, which may be stale or inaccurate. Enter each
antenna height in metres above ground. The initial 2 m is editable.

## Elevation data

Obtain uncompressed SRTM HGT files from a trusted source such as
[NASA Earthdata](https://www.earthdata.nasa.gov/data/instruments/srtm).
Keep the original southwest corner name, for example `N12E077.hgt`.
The suggested filename appears below each valid coordinate. Tap **Add HGT
tile** once per file. Include any intervening tiles. Meshbase uses up to
four tiles in memory during this visit. It does not fetch elevation data,
upload coordinates, transmit to a radio or save a new map layer.

The reader supports one-degree 1201 × 1201 and 3601 × 3601 grids of signed,
big-endian 16-bit metre heights, with rows starting at the north edge. Missing
coverage or a sampled void (-32768) stops the estimate.
See the [SRTM User Guide](https://lpdaac.usgs.gov/documents/179/SRTM_User_Guide_V3.pdf)
and [SRTM Quickstart](https://srtm.kurviger.de/Documentation/Quickstart.pdf).

## Reading the estimate

Tap **Estimate line of sight**. The filled profile shows ground elevation.
The accent line represents the straight path between the antenna tips.
The dot marks the lowest sampled clearance along the interior of that path.
Nonpositive clearance flags possible obstruction. Moving a point, editing an
antenna height or changing tiles invalidates the result.

For a planning estimate Meshbase places the two antennas on a sphere of
radius 6371 km plus terrain and antenna height. It divides the chord into
equal intervals using a target surface spacing of 12 m or less, compares each
radial altitude with the nearest grid sample, and reports approximate distance
along the surface. Grid resolution limits the detail. Supported distances are
1 m to 500 km and antenna heights are 0 to 1000 m. The vertical axis scales
independently of horizontal distance.

This geometric estimate cannot establish radio coverage. Terrain data may
miss small ridges, buildings and vegetation. The estimate excludes Fresnel
clearance, atmospheric refraction, antenna patterns, interference and power.
Check real links in the field.
