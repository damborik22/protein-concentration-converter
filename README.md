# Protein Lab Tools

Native iPhone and iPad app for protein work: mg/mL to molar and back, dilutions, buffers and master
mixes, serial dilutions, averages of repeated readings, sequence analysis like ProtParam, and step timers.
SwiftUI, iOS 17 or later, works offline. The list is kept on the device; export and import
use the same format as the web version.

- `Core/`: sums, number reading, import and export
- `App/`: the keypad, the protein list and storage
- `Tests/`: includes values from the web version's own formulas

## TestFlight

`.github/workflows/ios.yml` builds and tests every push on GitHub's Mac. On `main` it also
uploads to TestFlight once these repository secrets exist:

| Secret | Value |
|---|---|
| `ASC_KEY_ID` | Key ID of an App Store Connect team API key with the Admin role |
| `ASC_ISSUER_ID` | Issuer ID shown above the list of keys |
| `ASC_KEY_P8` | full text of the `.p8` file |

Bundle ID: `cz.damborik.stockconverter`.
