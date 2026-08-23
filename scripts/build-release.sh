#!/bin/bash
# Release build script

set -e

echo "🚀 Building release APK..."

# Get version from pubspec
VERSION=$(grep '^version:' pubspec.yaml | awk '{print $2}' | sed 's/\+.*//')
echo "📦 Version: $VERSION"

# Clean previous builds
echo "🧹 Cleaning previous builds..."
flutter clean

# Get dependencies
echo "📥 Getting dependencies..."
flutter pub get

# Run tests
echo "🧪 Running tests..."
flutter test

# Build release APK
echo "🏗️  Building release APK..."
flutter build apk --release --target-platform=android-arm,android-arm64

# Build App Bundle
echo "📦 Building App Bundle..."
flutter build appbundle --release --target-platform=android-arm,android-arm64

# Create output directory
mkdir -p build/releases
mkdir -p build/play-store/whatsnew

# Copy APK
cp build/app/outputs/flutter-apk/app-release.apk build/releases/app-$VERSION.apk

# Copy bundle
cp build/app/outputs/bundle/release/app-release.aab build/releases/app-$VERSION.aab

# Generate changelog
echo "## Release $VERSION" > build/releases/CHANGELOG.md
git log --oneline -20 >> build/releases/CHANGELOG.md

echo ""
echo "✅ Build complete!"
echo "📱 APK: build/releases/app-$VERSION.apk"
echo "📦 Bundle: build/releases/app-$VERSION.aab"
echo ""
echo "Next steps:"
echo "1. Sign the APK with your keystore"
echo "2. Test on device"
echo "3. Upload to Play Store or distribute via GitHub Releases"
