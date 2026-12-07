# Changelog

## [4.2.0](https://github.com/halifox/nat/compare/4.1.1...4.2.0) (2026-12-07)


### Features

* added address family selection for STUN tests ([34cb660](https://github.com/halifox/nat/commit/34cb6609ac36931e771e113950803c4b50cf2858))
* added new Flutter project structure ([788830a](https://github.com/halifox/nat/commit/788830aa6596afc5494cfdd16a1fa1f64a5cf243))
* added new NAT diagnostics UI and functionality ([c8c091d](https://github.com/halifox/nat/commit/c8c091d6c713c865430d1b81eb2de2e52841b77f))
* **android:** export packet captures and CSV documents ([1e7b417](https://github.com/halifox/nat/commit/1e7b41782bc31357a8e57eae6926384c805e44f1))
* **app:** add adaptive diagnostic navigation and server catalog ([5ed7c58](https://github.com/halifox/nat/commit/5ed7c588170ad50adeab5817871cc7390024bc88))
* **app:** integrate diagnostic routes, presets, and reports ([10c07dd](https://github.com/halifox/nat/commit/10c07dde2f5794ec194ec82771f30ddfbb3bc684))
* **diagnostics:** add a task-oriented dashboard and guided run ([9fde052](https://github.com/halifox/nat/commit/9fde052bf88c619b729ca7c732806f09f24215dc))
* **diagnostics:** add adaptive network testing tools ([fb1525c](https://github.com/halifox/nat/commit/fb1525c9c1823cf717a3e634556d9cc8b05d1432))
* **ios:** adapt workspaces to iPhone Duo ([74f869c](https://github.com/halifox/nat/commit/74f869cbd662ffa5cec75c0ab689687cea5f219d))
* **l10n:** add Simplified Chinese and English support ([69c845d](https://github.com/halifox/nat/commit/69c845dc84e91a14204da02973cd5b834f4493ba))
* localize NAT Toolbox and automate releases ([2e891a7](https://github.com/halifox/nat/commit/2e891a781001c4ea415b9d8471e13f54c4c49d14))
* **nat:** add advanced network and gateway diagnostics ([63ee518](https://github.com/halifox/nat/commit/63ee518cd687d552ee6dcc140936db1501a9f914))
* **peer:** add paired ICE and controlled probes ([7e89f32](https://github.com/halifox/nat/commit/7e89f320d6acf991f8a5184d356809416af46527))
* **peer:** verify independent TCP and UDP inbound paths ([76d6e7f](https://github.com/halifox/nat/commit/76d6e7f5b3fb6123cc94090ec8a897cab65f50b3))
* **reports:** present shareable diagnostic summaries ([680fceb](https://github.com/halifox/nat/commit/680fceb6ffbc678dba31e19964c874531fde9431))
* **service:** add self-hosted pairing and controlled probes ([a0b71fa](https://github.com/halifox/nat/commit/a0b71fa326d06214717c69c90e61227549deed84))
* **stun:** add secure transports and packet diagnostics ([13f4abf](https://github.com/halifox/nat/commit/13f4abf5dbcde5aafc92000334fbdc0aea6959b5))
* **turn:** verify relay transports and allocation lifecycle ([1d403ee](https://github.com/halifox/nat/commit/1d403ee761aa2eae29bab034ea192f8028fdc835))
* **ui:** adopt Material 3 Expressive across diagnostic workspaces ([989f28f](https://github.com/halifox/nat/commit/989f28f4cb48e078aaac5de9bc914ac6a41b6ecf))
* **ui:** rebuild adaptive diagnostic and report workspaces ([021b816](https://github.com/halifox/nat/commit/021b816f1298fcd6998c15be7327123de9cf508a))
* **ui:** redesign adaptive diagnostic workspaces ([2dbad51](https://github.com/halifox/nat/commit/2dbad510bab064c1c668d679bdd25909b01b9e02))
* **widgets:** introduced adaptive list tile component ([5adaff6](https://github.com/halifox/nat/commit/5adaff67bd7d983d8caa68978f7a67c4a1ee75ab))
* **workspaces:** organize tools, node selection and report comparison ([4f27e4d](https://github.com/halifox/nat/commit/4f27e4d5353c88e83e8fe1f31599e1deaad76b2f))


### Bug Fixes

* **deploy:** enable coturn DTLS listeners explicitly ([d14235a](https://github.com/halifox/nat/commit/d14235a1e9a92e5bb3dc29df8c770fd61fb1cf1b))
* **diagnostics:** simplify Chinese labels and preserve interface JSON keys ([d250957](https://github.com/halifox/nat/commit/d250957c5eb112b27e4189ac44ce58efb6a37db6))
* **dtls:** provision Android trust and verify secure transports ([24a6374](https://github.com/halifox/nat/commit/24a6374ee521bdda88b1515c9d76743c63711be1))
* **flutter:** migrate Material imports for Flutter 3.50 ([bd9aead](https://github.com/halifox/nat/commit/bd9aeadc062faa7ec64eda630434644b49b276fd))
* **layout:** fit diagnostic controls in narrow windows ([64e23dd](https://github.com/halifox/nat/commit/64e23dd91b7c13af4a53470b3eabea180078a087))
* **macos:** prevent crashes in selectable diagnostic output ([45059fc](https://github.com/halifox/nat/commit/45059fc55c8a337ba7d1181af64821903bf27893))
* **macos:** prevent crashes when updating STUN output ([c0581f4](https://github.com/halifox/nat/commit/c0581f45c17776d7425d14cf6eba14e837ac1c60))
* **navigation:** expose back actions on diagnostic routes ([ac79119](https://github.com/halifox/nat/commit/ac791194532da57ad5ec8930b7f770779d77a75e))
* **navigation:** open mobile NAT settings above the app shell ([47d9e17](https://github.com/halifox/nat/commit/47d9e1752cfc8d8bbe44f5d034885b09c63f4651))
* **network:** exclude IPv4-mapped addresses from DNS64 detection ([69e60af](https://github.com/halifox/nat/commit/69e60af8ae93cb0bef2547c09ccc55411fbc7265))
* **stun:** detect hairpinning through endpoint-dependent filtering ([3a5debd](https://github.com/halifox/nat/commit/3a5debdff9ef3ba70e882b0735be5eb21d92e0b9))
* **ui:** align grouped action button heights ([1739345](https://github.com/halifox/nat/commit/173934518ab0c1e89a9d08f00a187182d6043c1f))
* **ui:** keep diagnostic transitions and sharing feedback clear ([9b3c44c](https://github.com/halifox/nat/commit/9b3c44cfa58fa821774d9f85b837f20afa964122))

## [4.1.1](https://github.com/halifox/nat/compare/4.1.0...4.1.1) (2026-12-07)

### Maintenance

* Update Dart dependencies, Android Gradle tooling, and the release workflows.
* Clarify macOS and iOS installation and provide APK installation guidance.
* Restore native diagnostic smoke-test coverage for localized reports.

## [4.1.0](https://github.com/halifox/nat/compare/4.0.0...4.1.0) (2026-12-06)


### Features

* added address family selection for STUN tests ([34cb660](https://github.com/halifox/nat/commit/34cb6609ac36931e771e113950803c4b50cf2858))
* added new Flutter project structure ([788830a](https://github.com/halifox/nat/commit/788830aa6596afc5494cfdd16a1fa1f64a5cf243))
* added new NAT diagnostics UI and functionality ([c8c091d](https://github.com/halifox/nat/commit/c8c091d6c713c865430d1b81eb2de2e52841b77f))
* **android:** export packet captures and CSV documents ([1e7b417](https://github.com/halifox/nat/commit/1e7b41782bc31357a8e57eae6926384c805e44f1))
* **app:** add adaptive diagnostic navigation and server catalog ([5ed7c58](https://github.com/halifox/nat/commit/5ed7c588170ad50adeab5817871cc7390024bc88))
* **app:** integrate diagnostic routes, presets, and reports ([10c07dd](https://github.com/halifox/nat/commit/10c07dde2f5794ec194ec82771f30ddfbb3bc684))
* **diagnostics:** add a task-oriented dashboard and guided run ([9fde052](https://github.com/halifox/nat/commit/9fde052bf88c619b729ca7c732806f09f24215dc))
* **diagnostics:** add adaptive network testing tools ([fb1525c](https://github.com/halifox/nat/commit/fb1525c9c1823cf717a3e634556d9cc8b05d1432))
* **ios:** adapt workspaces to iPhone Duo ([74f869c](https://github.com/halifox/nat/commit/74f869cbd662ffa5cec75c0ab689687cea5f219d))
* **l10n:** add Simplified Chinese and English support ([69c845d](https://github.com/halifox/nat/commit/69c845dc84e91a14204da02973cd5b834f4493ba))
* localize NAT Toolbox and automate releases ([2e891a7](https://github.com/halifox/nat/commit/2e891a781001c4ea415b9d8471e13f54c4c49d14))
* **nat:** add advanced network and gateway diagnostics ([63ee518](https://github.com/halifox/nat/commit/63ee518cd687d552ee6dcc140936db1501a9f914))
* **peer:** add paired ICE and controlled probes ([7e89f32](https://github.com/halifox/nat/commit/7e89f320d6acf991f8a5184d356809416af46527))
* **peer:** verify independent TCP and UDP inbound paths ([76d6e7f](https://github.com/halifox/nat/commit/76d6e7f5b3fb6123cc94090ec8a897cab65f50b3))
* **reports:** present shareable diagnostic summaries ([680fceb](https://github.com/halifox/nat/commit/680fceb6ffbc678dba31e19964c874531fde9431))
* **service:** add self-hosted pairing and controlled probes ([a0b71fa](https://github.com/halifox/nat/commit/a0b71fa326d06214717c69c90e61227549deed84))
* **stun:** add secure transports and packet diagnostics ([13f4abf](https://github.com/halifox/nat/commit/13f4abf5dbcde5aafc92000334fbdc0aea6959b5))
* **turn:** verify relay transports and allocation lifecycle ([1d403ee](https://github.com/halifox/nat/commit/1d403ee761aa2eae29bab034ea192f8028fdc835))
* **ui:** adopt Material 3 Expressive across diagnostic workspaces ([989f28f](https://github.com/halifox/nat/commit/989f28f4cb48e078aaac5de9bc914ac6a41b6ecf))
* **ui:** rebuild adaptive diagnostic and report workspaces ([021b816](https://github.com/halifox/nat/commit/021b816f1298fcd6998c15be7327123de9cf508a))
* **ui:** redesign adaptive diagnostic workspaces ([2dbad51](https://github.com/halifox/nat/commit/2dbad510bab064c1c668d679bdd25909b01b9e02))
* **widgets:** introduced adaptive list tile component ([5adaff6](https://github.com/halifox/nat/commit/5adaff67bd7d983d8caa68978f7a67c4a1ee75ab))
* **workspaces:** organize tools, node selection and report comparison ([4f27e4d](https://github.com/halifox/nat/commit/4f27e4d5353c88e83e8fe1f31599e1deaad76b2f))


### Bug Fixes

* **deploy:** enable coturn DTLS listeners explicitly ([d14235a](https://github.com/halifox/nat/commit/d14235a1e9a92e5bb3dc29df8c770fd61fb1cf1b))
* **diagnostics:** simplify Chinese labels and preserve interface JSON keys ([d250957](https://github.com/halifox/nat/commit/d250957c5eb112b27e4189ac44ce58efb6a37db6))
* **dtls:** provision Android trust and verify secure transports ([24a6374](https://github.com/halifox/nat/commit/24a6374ee521bdda88b1515c9d76743c63711be1))
* **flutter:** migrate Material imports for Flutter 3.50 ([bd9aead](https://github.com/halifox/nat/commit/bd9aeadc062faa7ec64eda630434644b49b276fd))
* **layout:** fit diagnostic controls in narrow windows ([64e23dd](https://github.com/halifox/nat/commit/64e23dd91b7c13af4a53470b3eabea180078a087))
* **macos:** prevent crashes in selectable diagnostic output ([45059fc](https://github.com/halifox/nat/commit/45059fc55c8a337ba7d1181af64821903bf27893))
* **macos:** prevent crashes when updating STUN output ([c0581f4](https://github.com/halifox/nat/commit/c0581f45c17776d7425d14cf6eba14e837ac1c60))
* **navigation:** expose back actions on diagnostic routes ([ac79119](https://github.com/halifox/nat/commit/ac791194532da57ad5ec8930b7f770779d77a75e))
* **navigation:** open mobile NAT settings above the app shell ([47d9e17](https://github.com/halifox/nat/commit/47d9e1752cfc8d8bbe44f5d034885b09c63f4651))
* **network:** exclude IPv4-mapped addresses from DNS64 detection ([69e60af](https://github.com/halifox/nat/commit/69e60af8ae93cb0bef2547c09ccc55411fbc7265))
* **stun:** detect hairpinning through endpoint-dependent filtering ([3a5debd](https://github.com/halifox/nat/commit/3a5debdff9ef3ba70e882b0735be5eb21d92e0b9))
* **ui:** align grouped action button heights ([1739345](https://github.com/halifox/nat/commit/173934518ab0c1e89a9d08f00a187182d6043c1f))
* **ui:** keep diagnostic transitions and sharing feedback clear ([9b3c44c](https://github.com/halifox/nat/commit/9b3c44cfa58fa821774d9f85b837f20afa964122))

## 更新日志

历史版本见 [GitHub Releases](https://github.com/halifox/nat/releases)。
