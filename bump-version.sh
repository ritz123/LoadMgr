#!/bin/bash
# Bump Version Script
# Usage: ./bump-version.sh [major|minor|patch] or ./bump-version.sh 1.1.0

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSION_FILE="$SCRIPT_DIR/VERSION"

# Function to bump version
bump_version() {
    local current="$1"
    local part="$2"
    
    IFS='.' read -r major minor patch <<< "$current"
    
    case "$part" in
        major)
            echo "$((major + 1)).0.0"
            ;;
        minor)
            echo "$major.$((minor + 1)).0"
            ;;
        patch)
            echo "$major.$minor.$((patch + 1))"
            ;;
        *)
            echo "Error: Invalid bump part '$part'" >&2
            return 1
            ;;
    esac
}

# Get current version
CURRENT_VERSION=$(cat "$VERSION_FILE")
echo "Current version: $CURRENT_VERSION"

# Determine new version
if [ -n "$1" ]; then
    if [[ "$1" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        # Direct version like "1.2.0"
        NEW_VERSION="$1"
    else
        # Bump like "major", "minor", "patch"
        NEW_VERSION=$(bump_version "$CURRENT_VERSION" "$1")
    fi
else
    # Default: bump patch
    NEW_VERSION=$(bump_version "$CURRENT_VERSION" "patch")
fi

echo "New version: $NEW_VERSION"

# Update VERSION file
echo "$NEW_VERSION" > "$VERSION_FILE"

# Update debian control file
sed -i "s/^Version:.*/Version: $NEW_VERSION/" "$SCRIPT_DIR/load-manager-debian/DEBIAN/control"

# Build the package
cd "$SCRIPT_DIR"
rm -f load-manager_*.deb
dpkg-deb --build load-manager-debian "load-manager_${NEW_VERSION}_all.deb"

# Configure git if not already done
if [ -z "$(git config user.name 2>/dev/null)" ]; then
    git config user.name "Your Name"
    git config user.email "your.email@example.com"
fi

# Commit changes
git add VERSION load-manager-debian/DEBIAN/control load-manager_*.deb
git commit -m "chore: Bump version to v$NEW_VERSION

- Updated VERSION file
- Updated debian package version
- Rebuilt package: load-manager_${NEW_VERSION}_all.deb"

# Create and push tag
git tag -a "v${NEW_VERSION}" -m "Version v${NEW_VERSION}

## Changes in v${NEW_VERSION}:

- Auto-limit load management with hybrid SIGSTOP/SIGKILL approach
- 30-second monitoring intervals
- Automatic service and application management
- Interactive diagnosis tool

## Installation:

\`\`\`bash
sudo dpkg -i load-manager_${NEW_VERSION}_all.deb
\`\`\`

## GitHub Actions will automatically build and publish the new package."</ARGUMENT_ARRAY_START
git push origin main --tags
git push origin "v${NEW_VERSION}"

echo ""
echo "✅ Successfully bumped to v$NEW_VERSION"
echo "📦 Package: load-manager_${NEW_VERSION}_all.deb (8K)"
echo "🏷️  Tag: v${NEW_VERSION} pushed to GitHub"
echo "🚀 GitHub Actions will build and publish automatically"