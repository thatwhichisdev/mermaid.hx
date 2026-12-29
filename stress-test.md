# Mermaid stress test

Run `:mermaid-render` inside a fence or `:mermaid-render-all` for all five. Use `:mermaid-clear` to restore the source view.

## Release matrix

Follow four builds from checkout to publication. Look for the shared reports, audit log and metrics across lanes.

```mermaid
flowchart TD
    Push --> Checkout
    Tag --> Checkout
    Checkout --> B0[Linux x64]
    B0 --> N0x0[Build] --> N0x1[Unit tests] --> N0x2[Package] --> N0x3[Sign] --> N0x4[Canary] --> N0x5[Health check] --> N0x6[Promote] --> Manifest
    N0x1 --> Reports
    N0x3 --> Audit
    N0x5 --> Metrics
    Checkout --> B1[Linux ARM]
    B1 --> N1x0[Build] --> N1x1[Unit tests] --> N1x2[Package] --> N1x3[Sign] --> N1x4[Canary] --> N1x5[Health check] --> N1x6[Promote] --> Manifest
    N1x1 --> Reports
    N1x3 --> Audit
    N1x5 --> Metrics
    Checkout --> B2[macOS ARM]
    B2 --> N2x0[Build] --> N2x1[Unit tests] --> N2x2[Package] --> N2x3[Sign] --> N2x4[Canary] --> N2x5[Health check] --> N2x6[Promote] --> Manifest
    N2x1 --> Reports
    N2x3 --> Audit
    N2x5 --> Metrics
    Checkout --> B3[Windows x64]
    B3 --> N3x0[Build] --> N3x1[Unit tests] --> N3x2[Package] --> N3x3[Sign] --> N3x4[Canary] --> N3x5[Health check] --> N3x6[Promote] --> Manifest
    N3x1 --> Reports
    N3x3 --> Audit
    N3x5 --> Metrics
    Reports --> Gate
    Audit --> Gate
    Metrics --> Gate
    Manifest --> Gate
    Gate --> Publish
    Gate --> Rollback
    Rollback --> Alert
    Publish --> Mirrors
    Publish --> Changelog
    Publish --> Registry
```

## Checkout under contention

A long sequence with a retry, a declined payment and a successful second attempt. Scroll down to the receipt.

```mermaid
sequenceDiagram
    participant Buyer
    participant Orders
    participant Stock
    participant Bank
    Buyer->>Orders: Create order
    Orders->>Stock: Reserve items
    Stock-->>Orders: Version conflict
    Orders->>Stock: Read latest quantities
    Stock-->>Orders: Three units left
    Orders->>Stock: Retry reservation
    Stock-->>Orders: Hold H17
    Orders->>Bank: Authorize card
    Bank-->>Orders: Declined
    Orders->>Stock: Release H17
    Stock-->>Orders: Released
    Orders-->>Buyer: Payment required
    Buyer->>Orders: Resume order
    Orders->>Stock: Reserve again
    Stock-->>Orders: Hold H18
    Orders->>Bank: Authorize new card
    Bank-->>Orders: Approved
    Orders->>Stock: Commit H18
    Stock-->>Orders: Allocated
    Orders->>Bank: Capture payment
    Bank-->>Orders: Settled
    Orders-->>Buyer: Confirmed
    Orders->>Stock: Pick items
    Stock->>Orders: Shipment ready
    Orders->>Buyer: Shipment ready
    Orders-->>Buyer: Receipt and tracking
```

## Railway operations

Twelve station stops with six messages each. Scroll to the depot, then check that the next heading is still reachable.

```mermaid
sequenceDiagram
    participant Train
    participant Station
    participant Control
    Train->>Station: Approach 1
    Station->>Control: Request track 1
    Control-->>Station: Clear
    Station-->>Train: Enter platform 1
    Train->>Control: Arrived 1
    Control-->>Train: Depart
    Train->>Station: Approach 2
    Station->>Control: Request track 2
    Control-->>Station: Clear
    Station-->>Train: Enter platform 2
    Train->>Control: Arrived 2
    Control-->>Train: Depart
    Train->>Station: Approach 3
    Station->>Control: Request track 3
    Control-->>Station: Clear
    Station-->>Train: Enter platform 3
    Train->>Control: Arrived 3
    Control-->>Train: Depart
    Train->>Station: Approach 4
    Station->>Control: Request track 4
    Control-->>Station: Clear
    Station-->>Train: Enter platform 4
    Train->>Control: Arrived 4
    Control-->>Train: Depart
    Train->>Station: Approach 5
    Station->>Control: Request track 5
    Control-->>Station: Clear
    Station-->>Train: Enter platform 5
    Train->>Control: Arrived 5
    Control-->>Train: Depart
    Train->>Station: Approach 6
    Station->>Control: Request track 6
    Control-->>Station: Clear
    Station-->>Train: Enter platform 6
    Train->>Control: Arrived 6
    Control-->>Train: Depart
    Train->>Station: Approach 7
    Station->>Control: Request track 7
    Control-->>Station: Clear
    Station-->>Train: Enter platform 7
    Train->>Control: Arrived 7
    Control-->>Train: Depart
    Train->>Station: Approach 8
    Station->>Control: Request track 8
    Control-->>Station: Clear
    Station-->>Train: Enter platform 8
    Train->>Control: Arrived 8
    Control-->>Train: Depart
    Train->>Station: Approach 9
    Station->>Control: Request track 9
    Control-->>Station: Clear
    Station-->>Train: Enter platform 9
    Train->>Control: Arrived 9
    Control-->>Train: Depart
    Train->>Station: Approach 10
    Station->>Control: Request track 10
    Control-->>Station: Clear
    Station-->>Train: Enter platform 10
    Train->>Control: Arrived 10
    Control-->>Train: Depart
    Train->>Station: Approach 11
    Station->>Control: Request track 11
    Control-->>Station: Clear
    Station-->>Train: Enter platform 11
    Train->>Control: Arrived 11
    Control-->>Train: Depart
    Train->>Station: Approach 12
    Station->>Control: Request track 12
    Control-->>Station: Clear
    Station-->>Train: Enter platform 12
    Train->>Control: Arrived 12
    Control-->>Train: Depart
    Train->>Control: Depot reached
```

## Spacecraft recovery

Look for loops back to navigation, the emergency shutdown path and the final shutdown.

```mermaid
stateDiagram-v2
    [*] --> Dormant
    Dormant --> Booting
    Booting --> Diagnostics
    Diagnostics --> SafeMode
    Diagnostics --> Calibrating
    Calibrating --> Acquiring
    Acquiring --> Tracking
    Acquiring --> Searching
    Searching --> Acquiring
    Searching --> SafeMode
    Tracking --> Navigating
    Navigating --> Correcting
    Correcting --> Navigating
    Navigating --> Orbiting
    Orbiting --> Mapping
    Mapping --> Transmitting
    Transmitting --> Mapping
    Transmitting --> Orbiting
    Orbiting --> Descending
    Descending --> Braking
    Braking --> Hovering
    Hovering --> Descending
    Hovering --> Touchdown
    SafeMode --> Charging
    Charging --> Emergency
    Emergency --> Shutdown
    Touchdown --> Sampling
    Sampling --> Uploading
    Uploading --> Sleeping
    Sleeping --> Sampling
    Sleeping --> Shutdown
    Shutdown --> [*]
```

## Global event pipeline

A deliberately wide graph with Unicode labels. Compare the inline view with horizontal scrolling in the popup.

```mermaid
graph LR
    Kyiv[Київ] --> Europe
    Berlin --> Europe
    Paris --> Europe
    Tokyo[東京] --> Asia
    Seoul --> Asia
    Taipei --> Asia
    Lima --> Americas
    Toronto --> Americas
    Bogota[Bogotá] --> Americas
    Europe --> Normalize
    Asia --> Normalize
    Americas --> Normalize
    Normalize --> Validate
    Validate --> Quarantine
    Quarantine --> Replay
    Replay --> Normalize
    Validate --> Partition
    Partition --> Orders
    Partition --> Payments
    Partition --> Inventory
    Orders --> Join
    Payments --> Join
    Inventory --> Join
    Join --> Aggregate
    Aggregate --> Warehouse
    Aggregate --> Cache
    Aggregate --> Alerts
    Warehouse --> Reports
    Cache --> Dashboard
    Alerts --> Pager
    Pager --> OnCall
    Reports --> Archive
    Dashboard --> Operations
    OnCall --> Operations
```

End of file. This line should appear below the last diagram.
