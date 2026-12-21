---
title: "Understand delivery estimates"
description: "Read direct-message statistics and decide when an experimental acknowledgement estimate is useful."
sidebar:
  order: 4
---

Open **Contacts**, choose a chat contact and tap **Delivery insights**. Start with the observed results. Use **Refresh** when a late acknowledgement arrives or you remove history.

![Delivery insights showing direct-message results and the experimental Delivery predictions switch](/screens/delivery.webp)

*You can review past acknowledgements with predictions turned off.*

## Read the evidence

- **Acknowledged** counts direct-message parts that received a matching acknowledgement (ACK). This confirms a radio-level response. Only the recipient can tell you whether a person read the message.
- **Submitted** counts eligible outbound direct parts using their latest recorded state. Queued work still waiting for the radio is separate. A retried part counts once. An ACK after a retry cannot prove which attempt succeeded.
- **Median round trip** uses only recorded timings. For three measured times of 2, 4 and 20 seconds, the median is 4 seconds. Check how many measurements contributed.
- Channel traffic cannot provide the same direct ACK result. Open the main [Insights overview](/insights/health/) for broader activity.

## Enable or remove predictions

**Delivery predictions · Experimental** starts off. Turn it on here to enable estimates for direct chats on this phone. Each estimate uses that conversation’s own eligible history. The preference applies across contacts. Switch it off from any chat contact’s Delivery insights to stop displaying predictions.

Expand **How the estimate works**. An estimate needs all three conditions.

| Condition | Why it matters |
| --- | --- |
| At least 10 eligible parts in the last seven days | A few replies give very little evidence. |
| At least 24 hours from earliest to latest eligible part | One short burst cannot stand in for several sessions. |
| At least one eligible part in the last 72 hours | Old results may describe a different route. |

The estimate uses phone submission time. Eligible parts have a recorded ACK tag and are acknowledged or unconfirmed. Pending sends, local failures, rejections, restored rows without tags and retried parts are excluded. Multipart drafts contribute one observation per eligible part. This is why the count can differ from the table above.

## Work through an example

If 8 of 10 eligible parts received ACKs and the time checks pass, Meshbase adds one to the ACK count and two to the total. That gives 9 ÷ 12, or **75%** for the next part under similar conditions. It is an estimate for one part. A long message or a changed route can behave differently.

Frequent retries can exclude more misses than successes and make an estimate optimistic. Direct conversations also use the radio’s six-byte public-key prefix, so a shared prefix can combine history. Verify identity separately. Predictions stay local and do not send probes, change routes or choose retries.
