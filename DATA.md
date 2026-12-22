## Data
- 118 elements. CIAAW 2024 https://www.ciaaw.org/atomic-weights.htm
- 181 country records. GeoNames countryInfo https://download.geonames.org/export/dump/countryInfo.txt under CC BY 4.0 https://creativecommons.org/licenses/by/4.0/ . Selected records, normalized spelling and aliases. Regions and single capitals reflect the source and may omit local nuances. The initial 132 examples were compared with https://github.com/samayo/country-json.
- 355 constants. NIST 2022 CODATA https://physics.nist.gov/cuu/Constants/Table/allascii.txt . Digit spacing normalized. Ellipses indicate truncated digits.


### Offline places

102 US chain listings were extracted from the public Restaurant structured data at https://hangryjoes.com/find-a-location on December 21, 2026. ZIP centers come from https://download.geonames.org/export/zip/US.zip via GeoNames, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/). Postal.tsv retains the ZIP, place, state and coordinates. Eight records without confirmed ZIP use a mean of the matching city's ZIP centers. Some entries lack complete street addresses. Distances are approximate and cannot represent driving times. The snapshot has no live opening information.

Plus → Import files accepts one JSON array at a time for extending the place directory. Each object needs string fields name, address, category and numeric lat and lon in decimal degrees. Imported entries persist locally and matching names with the same address are skipped. No external geocoder or continuous location tracing is used. Coordinates shared using the iPhone button are used only for a search. Manually entered ZIP codes and results remain in the conversation.
