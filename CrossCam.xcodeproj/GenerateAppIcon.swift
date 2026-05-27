#!/usr/bin/env swift

import AppKit
import Foundation

/// Script to generate CrossCam app icons from a simple design
/// Run this from Terminal: swift GenerateAppIcon.swift

struct IconGenerator {
    
    static func generateCrossCamIcon(size: CGSize, fileName: String) {
        let image = NSImage(size: size)
        image.lockFocus()
        
        // Background - gradient from dark to light blue
        let context = NSGraphicsContext.current!.cgContext
        
        // Create rounded rectangle background
        let rect = CGRect(origin: .zero, size: size)
        let cornerRadius = size.width * 0.22 // Apple's standard corner radius ratio
        let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
        
        // Gradient background
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [
            NSColor(red: 0.2, green: 0.3, blue: 0.5, alpha: 1.0).cgColor,
            NSColor(red: 0.1, green: 0.2, blue: 0.4, alpha: 1.0).cgColor
        ] as CFArray
        
        let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0])!
        
        context.saveGState()
        path.addClip()
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [])
        context.restoreGState()
        
        // Draw camera icon representation
        let iconInset = size.width * 0.25
        let iconRect = rect.insetBy(dx: iconInset, dy: iconInset)
        
        // Camera body
        NSColor.white.setFill()
        let cameraBody = NSBezierPath(roundedRect: iconRect, xRadius: size.width * 0.05, yRadius: size.width * 0.05)
        cameraBody.fill()
        
        // Camera lens (circle)
        let lensRadius = iconRect.width * 0.35
        let lensCenter = CGPoint(x: iconRect.midX, y: iconRect.midY)
        let lensRect = CGRect(x: lensCenter.x - lensRadius, y: lensCenter.y - lensRadius, width: lensRadius * 2, height: lensRadius * 2)
        
        NSColor(red: 0.2, green: 0.3, blue: 0.5, alpha: 1.0).setFill()
        let lens = NSBezierPath(ovalIn: lensRect)
        lens.fill()
        
        // Small viewfinder box
        let viewfinderSize = size.width * 0.1
        let viewfinderRect = CGRect(x: iconRect.maxX - viewfinderSize - iconInset * 0.3, y: iconRect.maxY - viewfinderSize - iconInset * 0.3, width: viewfinderSize, height: viewfinderSize * 0.6)
        NSColor(red: 1.0, green: 0.3, blue: 0.3, alpha: 1.0).setFill()
        let viewfinder = NSBezierPath(roundedRect: viewfinderRect, xRadius: 2, yRadius: 2)
        viewfinder.fill()
        
        image.unlockFocus()
        
        // Save image
        if let tiffData = image.tiffRepresentation,
           let bitmapImage = NSBitmapImageRep(data: tiffData),
           let pngData = bitmapImage.representation(using: .png, properties: [:]) {
            try? pngData.write(to: URL(fileURLWithPath: fileName))
            print("Generated: \(fileName)")
        }
    }
    
    static func generateAllIcons(outputDirectory: String = "./AppIcons") {
        // Create output directory
        try? FileManager.default.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)
        
        let iconSizes: [(size: CGFloat, name: String)] = [
            (1024, "AppIcon-1024"),           // App Store
            (180, "AppIcon-180"),             // iPhone @3x (60pt)
            (120, "AppIcon-120"),             // iPhone @2x (60pt)
            (87, "AppIcon-87"),               // Settings @3x (29pt)
            (80, "AppIcon-80"),               // Spotlight @2x (40pt)
            (58, "AppIcon-58"),               // Settings @2x (29pt)
            (120, "AppIcon-120-spotlight"),   // Spotlight @3x (40pt)
            (40, "AppIcon-40"),               // Notification @2x (20pt)
            (60, "AppIcon-60")                // Notification @3x (20pt)
        ]
        
        print("Generating CrossCam app icons...")
        for (size, name) in iconSizes {
            let fileName = "\(outputDirectory)/\(name).png"
            generateCrossCamIcon(size: CGSize(width: size, height: size), fileName: fileName)
        }
        print("\n✅ All icons generated in \(outputDirectory)/")
        print("\nNext steps:")
        print("1. Open your Xcode project")
        print("2. Select Assets.xcassets in Project Navigator")
        print("3. Click on 'AppIcon'")
        print("4. Drag and drop each icon into the appropriate slot")
        print("5. Clean build folder (Cmd+Shift+K)")
        print("6. Build and run on your device")
    }
}

// Run the generator
IconGenerator.generateAllIcons()
