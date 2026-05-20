# CrossCam App Privacy Configuration for App Store Connect

When you configure App Privacy in App Store Connect, use these exact answers:

---

## Data Types You Collect

### ✅ Location (Precise Location)
**Used for:** App Functionality  
**Linked to user?** NO  
**Used for tracking?** NO  
**Explanation:** "We use location to tag where videos were recorded. This data is saved to the video file's metadata and is not sent to any server."

---

### ✅ Audio Data
**Used for:** App Functionality  
**Linked to user?** NO  
**Used for tracking?** NO  
**Explanation:** "Audio is recorded as part of video capture and saved locally to the user's device. No audio data is transmitted."

---

### ✅ Photos or Videos
**Used for:** App Functionality  
**Linked to user?** NO  
**Used for tracking?** NO  
**Explanation:** "Videos are recorded and saved to the user's Camera Roll. All video data stays on the device."

---

## Data Types You DON'T Collect

- ❌ Contact Info (Name, Email, Phone, etc.)
- ❌ User Content (beyond photos/videos above)
- ❌ Browsing History
- ❌ Search History
- ❌ Identifiers
- ❌ Purchases
- ❌ Usage Data
- ❌ Diagnostics
- ❌ Other Data

---

## Export Compliance Questions

### Does your app use encryption?
**Answer:** NO

**Why:** Standard iOS system encryption and HTTPS don't count. You're only using AVFoundation for video recording, which doesn't use custom encryption.

**If asked for CCATS:** You don't need one for this app.

---

## Privacy Policy

For a simple app like CrossCam that doesn't collect or transmit data, you can use a simple privacy policy:

```
Privacy Policy for CrossCam

Last updated: March 10, 2026

Data Collection:
CrossCam does not collect, store, or transmit any personal data to servers. 
All recordings are saved locally to your device's Camera Roll.

Permissions:
- Camera: Required to record video
- Microphone: Required to record audio with video
- Location: Used to tag recordings with location metadata (stored locally only)
- Photos: Required to save videos to your Camera Roll

Third-Party Services:
CrossCam does not use any third-party analytics, advertising, or data collection services.

Data Storage:
All data remains on your device. We do not have access to your recordings.

Contact:
For questions about privacy, contact: your.email@example.com
```

**Where to host it:**
- GitHub Pages (free)
- Your personal website
- Notion (public page)
- Google Docs (public sharing)

---

## App Store Connect Settings Path

1. App Store Connect → My Apps → CrossCam
2. **App Information** (left sidebar)
3. Scroll to **Privacy Policy URL**
4. Enter your privacy policy URL
5. Click **Save**

Then:

1. **App Privacy** (left sidebar)
2. Click **Get Started** or **Edit**
3. Follow the questions above
4. Click **Publish**

---

## Screenshot Descriptions (Optional but Helpful)

When you submit to the App Store, you'll need screenshots. Here are good captions:

1. **Main Screen**: "Professional recording with intelligent lookback"
2. **Recording**: "Never miss a moment with 60-second lookback"
3. **Saved Video**: "Automatically saves to Camera Roll with location tags"
4. **Simple Interface**: "One tap to record, one tap to stop"

**Required Sizes:**
- 6.7" Display (iPhone 15 Pro Max): 1290 × 2796
- 6.5" Display (iPhone 11 Pro Max): 1242 × 2688
- 5.5" Display (iPhone 8 Plus): 1242 × 2208 (optional)

Use Xcode Simulator or iPhone to capture screenshots at these sizes.

---

Need help? Review the full guide in `TESTFLIGHT_GUIDE.md`
