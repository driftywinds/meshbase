---
title: "MeshCore glossary"
description: "A short reference for expressions, abbreviations and measurement units used across Meshbase."
sidebar:
  order: 1
---

## Connections and identities

| Term | Meaning in the app |
| --- | --- |
| Advert | A radio announcement about a node. It may contain an advertised position. Its receipt is a past observation. |
| BLE | Bluetooth Low Energy, the local wireless link between the phone and a companion. |
| CLI | Command-line interface. Commands target a particular radio or remote administration session. |
| Companion | The radio that accepts commands from the phone. |
| Contact slot | Space for an entry in the radio’s contact table. The phone directory can hold separate records. |
| Firmware | Software on the radio. Its role and protocol version determine which controls work. |
| Heard | Nodes observed on this phone for the radio, including nodes you have not saved. |
| Key prefix | A shortened part of a public key. Two keys can share a prefix. Compare full keys for identity checks. |
| Node | A radio identity on the mesh. One phone can work with different radios over time. |
| TCP | A connection over an IP network to a configured endpoint. Both ends need a reachable network path. |
| USB serial | A wired data connection from Android to a supported companion. A charging-only cable cannot carry commands. |

## Messages and routing

| Term | How to interpret it |
| --- | --- |
| ACK | An acknowledgement matched to a direct transmission. It does not establish that someone read it. |
| Airtime | Time spent transmitting over the shared radio channel. More parts and retries cost more airtime. |
| Channel | A shared conversation identified by compatible key material. A sender’s visible name can be imitated. |
| Flood | Forwarding through eligible repeaters without a fixed end-to-end path. |
| Hop | One stage along a route. A zero-hop advert stays local to direct listeners. |
| Multipart | A long draft sent as numbered, independently handled pieces. |
| Outbox | Phone-side list of pending sends and items needing attention. |
| Path hash | Short identifier used in route information. Several nodes can be candidates for the same short value. |
| Trace | A route observation. Missing coordinates or ambiguous identities can leave gaps on the map. |
| UTF-8 byte | Unit used to budget text. One visible character may consume several bytes. |

## Radio measurements

| Label | Unit | Meaning |
| --- | --- | --- |
| Frequency | MHz or kHz | Where the radio is tuned. 1 MHz equals 1,000 kHz. |
| BW | kHz | Bandwidth. Match the other stations’ configuration. |
| SF | Number | LoRa spreading factor. Changes how the signal is encoded and how long transmissions take. |
| CR | Ratio or code | Coding rate. Compare the actual setting rather than assuming every client labels it the same way. |
| RSSI | dBm | Received strength. Closer to zero is stronger for the negative readings usually seen here. |
| SNR | dB | Signal relative to noise. Some LoRa packets can be decoded at negative SNR. |
| Noise floor | dBm | Background noise estimate. Compare similar conditions with the same tuning. |
| Voltage | V or mV | 1,000 mV equals 1 V. Voltage is not a direct runtime estimate. |

## Files and maps

**GPX** stores tracks or other geographic data. **GeoJSON** describes features such as points, lines and polygons. **MBTiles** packages map tiles in one file. **SRTM** refers to elevation data used for the experimental terrain tool. **MiB** is a size unit equal to 1,048,576 bytes. A Meshbase **.mbak** file contains your selected encrypted backup sections.

See [import formats](/maps/imports/), [terrain limits](/maps/terrain/) and [backup exclusions](/settings/backups/) before moving data between devices.
