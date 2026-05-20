# CrossCam TestFlight Deployment Guide

This guide will help you submit CrossCam to TestFlight for beta testing.

## 📋 Pre-Flight Checklist

### ✅ Code Issues - FIXED
- [x] Main Actor isolation errors resolved
- [x] Info.plist created with required privacy descriptions
- [x] All permissions properly documented

### 🔧 Required Xcode Configuration

#### 1. Fix Info.plist Duplicate Error

The duplicate Info.plist error occurs when multiple build targets reference the same file. Here's how to fix it:

**Option A: Use the new Info.plist file**
1. Open your project in Xcode
2. Select the **CrossCam** target (blue icon)
3. Go to **Build Settings** tab
4. Search for `INFOPLIST_FILE`
5. Set it to: `Info.plist` (or delete the value to use the default)

**Option B: Remove duplicate from Build Phases**
1. Select your target → **Build Phases**
2. Expand **Copy Bundle Resources**
3. Look for duplicate Info.plist entries
4. Remove any duplicates (keep only one)

**Option C: Check for test target conflicts**
1. Check if CrossCamTests or CrossCamUITests have conflicting Info.plist settings
2. Make sure each target has its own Info.plist or none at all

#### 2. Configure App Identity

**In Xcode Target Settings (General Tab):**
- **Display Name**: CrossCam
- **Bundle Identifier**: `com.yourcompany.crosscam` (must be unique!)
- **Version**: `1.0`
- **Build**: `1`
- **Minimum Deployments**: iOS 17.0 or later (recommended for modern Swift features)

#### 3. Add App Icon

**Required for TestFlight!**
1. In Xcode, open **Assets.xcassets**
2. Select **AppIcon**
3. Add images for all required sizes:
   - 1024×1024 (App Store)
   - 60×60 @2x and @3x (iPhone App)
   - 40×40 @2x and @3x (Spotlight)
   - 29×29 @2x and @3x (Settings)

**Quick Tip**: Use a tool like [AppIconGenerator.com](https://www.appicon.co) to generate all sizes from one image.

#### 4. Configure Signing & Capabilities

1. Select target → **Signing & Capabilities**
2. **Team**: Select your Apple Developer account
3. Enable **Automatically manage signing**
4. Verify **Bundle Identifier** is unique and matches your App Store Connect app

**If you see signing errors:**
- Make sure you're logged into Xcode with your Apple ID (Xcode → Settings → Accounts)
- Your account must be part of the Apple Developer Program ($99/year)

---

## 🚀 Creating & Uploading Your Build

### Step 1: Select Build Destination

In Xcode toolbar, select:
- **Any iOS Device (arm64)** - for generic device
- OR select a connected physical iPhone/iPad

**⚠️ Important**: You cannot archive for simulator devices!

### Step 2: Create Archive

1. Menu: **Product** → **Archive**
2. Wait for build to complete (2-5 minutes)
3. **Organizer** window will open automatically
4. If not, open it via: **Window** → **Organizer**

### Step 3: Validate Archive (Optional but Recommended)

Before uploading:
1. Select your archive in Organizer
2. Click **Validate App**
3. Choose your distribution certificate
4. Wait for validation (checks for common issues)
5. Fix any errors before uploading

### Step 4: Distribute to App Store Connect

1. In Organizer, select your archive
2. Click **Distribute App**
3. Select **App Store Connect**
4. Click **Next**
5. Select **Upload**
6. Choose distribution options:
   - ✅ Upload your app's symbols (recommended - for crash reports)
   - ✅ Manage Version and Build Number (optional)
7. Select your signing certificate (automatic is easiest)
8. Review summary
9. Click **Upload**
10. Wait for upload to complete (5-15 minutes)

---

## 📱 App Store Connect Configuration

### 1. Create App Record (First Time Only)

1. Go to [App Store Connect](https://appstoreconnect.apple.com)
2. Click **My Apps**
3. Click the **+** button → **New App**
4. Fill in details:
   - **Platform**: iOS
   - **Name**: CrossCam (must be available on App Store)
   - **Primary Language**: English
   - **Bundle ID**: Select the one you used in Xcode
   - **SKU**: Any unique identifier (e.g., `crosscam-001`)
   - **User Access**: Full Access

### 2. Configure App Privacy

**Required before TestFlight external testing!**

1. In App Store Connect → Your App → **App Privacy**
2. Click **Get Started** or **Edit**
3. Answer privacy questions:

**Data Collection:**
- **Precise Location**: Yes
  - Purpose: "App Functionality"
  - Linked to user: No
  - Used for tracking: No

- **Audio Data**: Yes
  - Purpose: "App Functionality"
  - Linked to user: No
  - Used for tracking: No

- **Photos or Videos**: Yes
  - Purpose: "App Functionality"
  - Linked to user: No
  - Used for tracking: No

4. Click **Publish**

### 3. Set Up TestFlight

**Wait for Build Processing** (10-60 minutes after upload)
- You'll get an email when it's ready
- Build will appear in TestFlight tab

**Once build is available:**

1. Go to **TestFlight** tab
2. Select your build
3. Add **Test Information**:

```
What to Test:
- Test the 60-second lookback recording feature
- Verify videos save correctly to Camera Roll
- Check location tagging on saved videos
- Test recording start/stop functionality
- Verify haptic feedback and audio cues

Description:
CrossCam is a video recording app with intelligent lookback capture. 
When you hit record, it automatically includes the previous 60 seconds 
of footage, so you never miss the moment.

Feedback Email: your.email@example.com
```

4. **Export Compliance**: Answer questions
   - "Does your app use encryption?" → **NO** (unless you added it)
   - If YES, you'll need to provide compliance docs

### 4. Add Testers

**Internal Testing** (up to 100 testers, no review needed):
1. TestFlight tab → Internal Testing → Default
2. Click **+** next to Testers
3. Add testers by email (must have Apple IDs)
4. They'll get email invites instantly

**External Testing** (up to 10,000 testers, requires Apple review):
1. TestFlight tab → External Testing
2. Create new group (e.g., "Beta Testers")
3. Add the build
4. Add testers
5. Submit for Review (usually approved in 24-48 hours)

---

## 🔍 Common Issues & Solutions

### "No accounts with App Store Connect access"
- Go to Xcode → Settings → Accounts
- Add your Apple ID
- Make sure it's part of Apple Developer Program

### "Failed to create provisioning profile"
- Your Bundle ID might be registered to another account
- Try a different Bundle ID
- Or revoke certificates in developer.apple.com

### "Missing App Icon"
- TestFlight requires a 1024×1024 App Store icon
- Add it in Assets.xcassets → AppIcon

### "Missing Compliance"
- Answer export compliance questions in App Store Connect
- Most apps without custom encryption select "No"

### "Build is invalid" / "Missing required architecture"
- Make sure you selected "Any iOS Device (arm64)"
- Don't build for simulator

### "App uses non-public API"
- Review Xcode warnings
- Remove any private framework usage
- Check third-party dependencies

---

## 📊 Post-Upload Checklist

After uploading to TestFlight:

- [ ] Check email for processing confirmation (10-60 min)
- [ ] Add test information in App Store Connect
- [ ] Configure app privacy settings
- [ ] Answer export compliance questions
- [ ] Add internal testers
- [ ] Submit for external testing (if needed)
- [ ] Send TestFlight link to testers
- [ ] Monitor crash reports in App Store Connect

---

## 🎯 TestFlight Distribution

Once approved, testers can install via:

1. **TestFlight app** from App Store (free)
2. Open invitation link you sent them
3. Install CrossCam
4. Provide feedback through TestFlight

**TestFlight Limitations:**
- Builds expire after 90 days
- 10,000 external testers max
- 100 internal testers max
- Limited to 100 groups

---

## 📝 Privacy Descriptions in Info.plist

Your Info.plist now includes these required privacy descriptions:

```xml
NSCameraUsageDescription
"CrossCam needs access to your camera to record video with a 60-second lookback buffer."

NSMicrophoneUsageDescription
"CrossCam needs access to your microphone to record audio with your video."

NSLocationWhenInUseUsageDescription
"CrossCam uses your location to automatically tag where your recordings were captured."

NSPhotoLibraryAddUsageDescription
"CrossCam needs permission to save your recordings to the Photos library."
```

These will be shown to users when they first launch the app.

---

## 🆘 Need Help?

**Apple Resources:**
- [TestFlight Documentation](https://developer.apple.com/testflight/)
- [App Store Connect Guide](https://developer.apple.com/app-store-connect/)
- [Apple Developer Forums](https://developer.apple.com/forums/)

**Common Questions:**
- Email: your-email@example.com
- Apple Developer Support: developer.apple.com/contact

---

## ✨ Next Steps After TestFlight

Once testing is complete:
1. Gather feedback from beta testers
2. Fix any reported bugs
3. Prepare App Store screenshots (required sizes)
4. Write App Store description
5. Submit for App Store review
6. Set pricing (free or paid)
7. Release to the world! 🎉

Good luck with your TestFlight launch! 🚀
