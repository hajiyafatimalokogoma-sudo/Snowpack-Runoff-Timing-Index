# Snowpack Runoff Timing Index

A blockchain-based hydropower hedging system that leverages snow water equivalent (SWE) and melt timing anomalies to provide financial protection against runoff timing risks.

## Overview

The Snowpack Runoff Timing Index is a sophisticated smart contract system designed to help hydropower operators, agricultural water users, and water resource managers hedge against the financial risks associated with anomalous snowmelt timing. By tracking snow water equivalent from multiple data sources and analyzing melt timing patterns, this system enables stakeholders to receive payouts when runoff arrives too early or too late relative to demand cycles.

## Problem Statement

Hydropower generation and agricultural water supply are critically dependent on the timing of snowmelt runoff. When snowmelt occurs:

- **Too Early**: Water arrives before peak demand periods, reducing revenue opportunities and potentially causing excess spill
- **Too Late**: Water arrives after critical demand windows, missing high-value generation or irrigation periods

Traditional insurance products often fail to adequately address these timing-specific risks, leaving operators exposed to significant revenue volatility.

## Solution

This system provides a decentralized, transparent, and automated hedging mechanism through three interconnected smart contracts:

### 1. Snow Oracle (`snow-oracle.clar`)
Aggregates and validates snow water equivalent (SWE) data from multiple sources including:
- SNOTEL (Snow Telemetry) ground stations
- Satellite retrievals and remote sensing data
- Regional snowpack measurements

The oracle ensures data integrity through multi-source validation and provides reliable snowpack metrics for downstream analysis.

### 2. Melt Timing (`melt-timing.clar`)
Analyzes snowmelt patterns to determine:
- **Center of Mass**: The temporal midpoint of runoff volume
- **Timing Anomalies**: Deviations from historical norms
- **Forecast Skill Blend**: Integration of predictive models with observed data

This contract calculates whether runoff is occurring earlier or later than expected relative to historical patterns and current demand profiles.

### 3. Hydro Payouts (`hydro-payouts.clar`)
Executes conditional payouts based on melt timing analysis:
- Automatic payout triggers when runoff timing exceeds defined thresholds
- Proportional compensation based on severity of timing deviation
- Transparent calculation methodology accessible to all participants

## Key Features

- **Decentralized Data**: No single point of failure for critical snowpack and timing data
- **Transparent Logic**: All payout calculations are publicly auditable on-chain
- **Automated Execution**: Smart contracts eliminate manual claims processing
- **Multi-Source Validation**: Reduces risk of data manipulation or single-source errors
- **Customizable Parameters**: Thresholds and payout curves can be tailored to specific basins and use cases

## Use Cases

### Hydropower Operators
Protect revenue against early/late runoff that misses peak price periods in electricity markets.

### Agricultural Water Districts
Ensure financial compensation when late snowmelt disrupts planting schedules or early season irrigation needs.

### Reservoir Managers
Hedge against operational challenges caused by anomalous runoff timing that affects storage optimization.

### Water Rights Holders
Mitigate financial impacts when timing shifts affect water availability during critical use periods.

## Technical Architecture

The system is built on the Stacks blockchain using Clarity smart contracts, providing:
- **Bitcoin-level security**: Settlements anchored to Bitcoin
- **Decidable language**: Contracts are analyzable and free from reentrancy vulnerabilities
- **Clear ownership**: Explicit principal-based access control

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts
- Familiarity with snowpack hydrology concepts

### Installation

```bash
# Clone the repository
git clone https://github.com/hajiyafatimalokogoma-sudo/Snowpack-Runoff-Timing-Index.git

# Navigate to project directory
cd Snowpack-Runoff-Timing-Index

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

### Development

```bash
# Create a new contract
clarinet contract new <contract-name>

# Start local development environment
clarinet console

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Specifications

### Snow Oracle
- Maintains registry of approved data sources
- Validates SWE measurements against quality thresholds
- Provides historical snowpack data queries
- Emits events for new data submissions

### Melt Timing
- Calculates runoff center-of-mass from flow data
- Compares current timing against climatological baseline
- Integrates forecast models for forward-looking risk assessment
- Determines timing anomaly severity

### Hydro Payouts
- Defines payout structure based on timing deviation
- Manages participant positions and collateral
- Executes settlement when conditions are met
- Handles fund distribution transparently

## Security Considerations

- All contracts are non-upgradeable after deployment
- No cross-contract calls to minimize attack surface
- Principal-based access control for administrative functions
- Extensive input validation on all public functions
- Time-locked operations for critical state changes

## Testing

The project includes comprehensive test suites covering:
- Contract deployment and initialization
- Data submission and validation
- Timing calculation accuracy
- Payout trigger conditions
- Edge cases and failure modes

Run tests with:
```bash
clarinet test
```

## Contributing

Contributions are welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet check` and `clarinet test`
5. Submit a pull request with detailed description

## License

This project is provided as-is for educational and research purposes.

## Disclaimer

This system is experimental and should not be used with real funds without proper auditing and risk assessment. Snowpack hydrology involves significant uncertainty, and past performance does not guarantee future accuracy. Users should consult with water resource professionals and legal counsel before deploying financial products based on this code.

## Contact

For questions, issues, or collaboration opportunities, please open an issue on GitHub.

---

**Built with Clarity on Stacks**
