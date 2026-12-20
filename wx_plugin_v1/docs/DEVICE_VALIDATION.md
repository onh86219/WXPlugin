# WeChat 8.0.81 device validation checklist

- [ ] Record device model, iOS version, WeChat version, app bundle identifier, TrollFools version, and injection runtime.
- [ ] Verify `WXPlugin.dylib` contains the expected `arm64` slice.
- [ ] Verify the filter limits loading to the WeChat process.
- [ ] Confirm the plugin load log appears once and no launch crash occurs.
- [ ] Verify the actual WeChat Settings controller and presentation callback from runtime evidence before implementing the Settings hook.
- [ ] Confirm the plugin home screen opens only from **WeChat > Me > Settings > WeChat Management**; it must not appear in iOS Settings or as a top-level Me-page item.
- [ ] Exercise each local-only module and confirm its data remains in the plugin's own storage.
- [ ] Confirm no local-preview/local-chat operation writes to WeChat's real message database or sends network messages.
- [ ] Verify destructive contact operations remain disabled until exact WeChat 8.0.81 semantics are proven.
- [ ] Verify automatic message/file sending remains disabled until an authorized and supported delivery mechanism is established.
- [ ] Test persistence, app restart, corrupted archive handling, and concurrent UI actions.
- [ ] Capture crash logs and test evidence; record each pass/fail rather than inferring success from injection alone.
