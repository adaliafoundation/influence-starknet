# Inventory v2 contract and SDK protocol

This release combines inventory logistics with prospecting. Orbital caches and
production/extraction cancellation are outside scope. Activation is an explicit
administrator action; new classes and SDK artifacts do not activate the rules.
Environment-specific operator commands belong in ignored `temp`, not this document.
Accounting activation is one-way once v2 commitments exist. Disabling the flag
would misclassify those records as legacy; pausing gameplay must preserve v2
settlement instead of reverting that accounting flag.

## Ownership and projected occupancy

Goods have one owner: actual Inventory contents, a packaged/in-flight Delivery,
an open sell Order, or an active production job. Scheduling summaries are not
spendable goods. Projected mass/volume include actual inventory, committed incoming
(including production outputs), and on-site escrow. Buy orders do not reserve goods
or hypothetical capacity. New buy-order fills recheck the buyer's destination
permission at fill time; old reserved orders keep their committed completion
rights. Marketplace transport must stay on the same asteroid; its existing orbital
hopper routes remain supported.
Open v2 buy orders increment `InventoryLogistics.open_buy_orders` for their
destination inventory. Partial fills retain the restriction; cancellation and
final fill each release one order. Voluntary ship movement, emergency cargo
purging and storage deconstruction require no open buy orders. Resulting deliveries
retain their separate incoming-operation restriction until settled. Forced
unpowered eviction remains possible; legacy bids retain their original reservations.
ADD_PRODUCTS authorizes overfilling as well as ordinary deposits, including public
and delegated access. The sender approves handling delay; separate recipient
approval is not required. Storage controllers should grant that permission accordingly.
Prospecting replacement becomes possible 24 hours after the latest sample
commitment, regardless of its handling or drilling completion time. Replacement
invalidates the old campaign; reaching the deadline alone does not close it.
A dispatched delivery owns its goods immediately; its source loading workload is virtual and paid at commitment. Packaged and open sell
escrow remain in the source footprint until sent, filled or cancelled.

Existing Inventory, Delivery, Order and Crew storage layouts remain unchanged.
Companion components track incoming/escrow totals, per-product quantities,
handling timestamps and pending food. Orders and production slots use spare bit 124
in their existing packed word for accounting mode; they add no version field or
storage slot. Delivery IDs and lifecycle status suffice without a receipt component. Product restrictions,
32-bit per-product storage bounds and 50-bit mass/volume bounds remain enforced.

For each dimension, with normalized occupancy u, accumulated overload work is
`F(u) = 864000 * max(0, u - 1)^3 / 3` seconds. Book the absolute difference between
start and end occupancy, rounded upward once. The greater mass/volume workload
wins. There is no new work below capacity, but existing booked waiting time remains.
The initial coefficient is 240 real-time hours; no additional hopper-speed
multiplier applies. Existing effective-capacity bonuses are snapshotted when booked.

Each inventory has one bidirectional virtual handling timestamp. Its next work
starts at max(now, handling_ready_at); only its workload advances the timestamp.
The resulting wait plus work is added to the operation's normal completion time.
Future production/arrival dates never advance the timestamp. Source and destination
are booked separately. This serializes booking workload, not physical arrival FIFO.

## Lifecycles

- Sending removes actual goods once, books source/destination work, and contributes
  to destination incoming through its existing ID and lifecycle status; there is no separate receipt record.
- Receipt replaces incoming with actual goods exactly once, preserving projected
  occupancy. Revoking ADD_PRODUCTS does not revoke an existing completion right.
- Packaging and sell-order creation remove spendable inventory and retain its
  escrow footprint. Acceptance/fills release escrow; cancellation does not refund
  or rewind already booked work.
- Production consumes inputs at start, books source handling, and forecasts output
  at its destination. It retains automatic output transport. Completion clears the
  output contribution, credits inventory, and releases the job slot. Extraction
  uses the same accounting mechanism and retains claim debiting at start.
- Food retains its previous last_fed behavior until storage arrival plus handling;
  the new benefit then becomes effective without another transaction. Crew readiness
  includes the return trip. PendingFood makes the timestamp explicit to SDK readers.
  Crew exchanges wait until that benefit arrives, preventing roster changes from
  losing or prematurely distributing food still in transit.
- Cancelling a v2 sent delivery starts RETURNING (status 5), not immediate credit.
  Only PACKAGED and SENT deliveries are cancellable: a second cancellation cannot
  clear a returning delivery or orphan its incoming balance. Marketplace deliveries
  use a virtual origin slot and must be received before any subsequent real-inventory transfer.
  Its finish is max(now, outward finish) plus a freshly quoted valid return journey
  and source-inventory incoming handling. Original queue work is not reclaimed.
- A stationary ship can be overfilled. Departure and landing/docking check effective flight mass and
  volume, legacy reservations, new incoming/escrow obligations and pending handling.
  Destructive building actions likewise cannot discard inventories with obligations.
- Forced unpowered eviction still clears an unauthorized ship from a lot or dock,
  including an overloaded ship. It grants no exemption for subsequent voluntary
  movement. A crew aboard its stationary ship in orbit can use DumpDelivery to
  permanently destroy selected goods, with the normal source handling workload.
  No delivery, escrow or recoverable debris is created. After excess cargo is
  discarded and handling has completed, the ship can land/dock within capacity.
  Future orbital storage will use a separate transfer action; jettison remains
  destructive.

## Signed quote protection

BeginLogistics and EndLogistics enclose the native calls, including any existing
mission-observation or payment calls. The approval belongs to one account and
transaction hash and bounds cumulative added logistics delay. A larger queue than
approved reverts the transaction atomically. The SDK flags one hour of additional
logistics delay for client confirmation. Pure reads and settlement do not book new
work. The client quotes the full batch by unsigned simulation before submission.
When quoted handling is zero it omits approval writes; subsequent congestion is
still rejected on chain. A reverted transaction rolls back game transfers, but
network fees can still apply.

## ID-based deprecation

Inventories and ships have no per-entity version flag: activation applies the new
rules to subsequent actions using any existing inventory. Already consumed inputs
are not charged again. Existing construction and ship-assembly jobs retain their
scheduled completion; they have no incoming inventory output to reclassify.

Activation records the greatest existing scoped Delivery ID. IDs less than or equal
to that cutoff retain legacy behavior; strictly greater IDs use v2. The activation
checks the operator's expected cutoff before changing any registry entry.

| Existing state at cutover | Behavior afterward |
| --- | --- |
| Sent delivery at/below cutoff | Preserve finish time; release its old reservation; never subtract unbooked v2 incoming |
| Packaged delivery at/below cutoff | Acceptance and completion remain legacy, even if accepted after activation |
| Open legacy buy order | Cancel releases remaining old reservation; a new fill creates a new-ID v2 delivery and converts only the filled amount |
| Open legacy sell order | Fill/cancel releases its old reservation; new deliveries receive their own v2 accounting |
| Running legacy process/extraction | Existing slot finishes with its accounting bit unset; release old reservation once |
| New job in a previously used slot | Its spare accounting bit identifies the new incoming contribution |

Orders and jobs do not share the Delivery ID namespace. Their spare accounting bits
are marked only for new work; they are not inferred from unrelated IDs. Do not
copy old reservation totals into new incoming or clear old movement locks globally.
New sell orders do not merge into an outstanding legacy order at the same key.

All audited systems are switched atomically through ConfigureInventory. The exact
ordered list is maintained in common/logistics.cairo and exported with the SDK
artifact manifest. Delay-aware food consumers must be included along with direct
inventory mutations. Legacy finish systems remain available. Existing component
versions continue describing event/storage schemas; the delivery cutoff describes
which gameplay accounting applies.

The administrator must use the hash-verified release manifest for these updates.
Activation checks the expected cutoff, ordered system names and nonzero class hashes;
it does not execute every replacement class to probe its version. Those probes
exceed the block gas limit and cannot establish that a class implements the rules.
