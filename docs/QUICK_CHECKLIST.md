# CrossCam TestFlight Quick Checklist

## 🚦 Pre-Flight - Do These First

### In Xcode Project Settings
- [ ] Fix Info.plist duplicate error (Build Settings → INFOPLIST_FILE)
- [ ] Set Bundle Identifier (e.g., `com.yourname.crosscam`)
- [ ] Set Version to `1.0`
- [ ] Set Build to `1`
- [ ] Add App Icon (1024×1024 required!)
- [ ] Select your Team in Signing & Capabilities
- [ ] Enable "Automatically manage signing"

### Build & Upload
- [ ] Select "Any iOS Device (arm64)" as destination
- [ ] Product → Archive
- [ ] Validate App (optional but recommended)
- [ ] Distribute App → App Store Connect → Upload
- [ ] Wait for email confirmation (10-60 min)

## 📱 In App Store Connect

### First-Time Setup
- [ ] Create new app record (if not exists)
- [ ] Configure App Privacy (Location, Audio, Photos)
- [ ] Answer Export Compliance questions

### TestFlight Configuration
- [ ] Wait for build to finish processing
- [ ] Add Test Information (what to test, description)
- [ ] Add internal testers (instant access)
- [ ] OR create external test group (needs review)
- [ ] Send TestFlight link to testers

## ✅ You're Done!

Testers will receive email invitations and can install via the TestFlight app.

---

## 🆘 Quick Troubleshooting

**Build fails?**
- Check you fixed Info.plist duplicate issue
- Verify all code errors are resolved

**Can't archive?**
- Must select device, not simulator
- Must be on "Any iOS Device (arm64)"

**Upload fails?**
- Need active Apple Developer Program membership ($99/year)
- Check you're logged in to Xcode (Settings → Accounts)

**Build stuck processing?**
- Normal! Can take up to 60 minutes
- You'll get an email when ready

---

**Full guide**: See `TESTFLIGHT_GUIDE.md` for detailed instructions.
