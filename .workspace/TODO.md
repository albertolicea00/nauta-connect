# NautaConnect monorepo TODO

## Migration completed

- [x] Create the root Git repository.
- [x] Import the extension history under `extension/`.
- [x] Import the macOS history under `macos/`.
- [x] Import the Windows history under `windows/`.
- [x] Add the `cli/` component placeholder to the monorepo.
- [x] Keep the three clients independently buildable and testable.
- [x] Keep `.workspace/nautapy` outside the root repository because it is an unrelated nested Git repository.
- [x] Add root-level monorepo documentation and ignore generated files.

## Remaining product work

- [ ] Run the complete login, timer, restart, and logout checklist on a real Nauta network.
- [ ] Verify the Chrome and Firefox permission prompts with the final packaged extension.
- [ ] Validate macOS menu bar behavior on the minimum supported macOS version.
- [ ] Validate Windows tray behavior on supported Windows versions using the native toolchain.
- [ ] Add low-time notifications where each platform supports them.
- [ ] Decide whether `nauta.cu` account features belong in a future release. They use a separate host and authentication flow.
- [ ] Publish release artifacts only after on-network validation and explicit authorization.

## Monorepo follow-up

- [ ] Add root-level CI orchestration while retaining component-specific workflows.
- [ ] Select the CLI technology and implement login, logout, status, and machine-readable output.
- [ ] Add a root development command that runs all host-compatible checks.
- [ ] Document the subtree import procedure for future upstream history synchronization.
