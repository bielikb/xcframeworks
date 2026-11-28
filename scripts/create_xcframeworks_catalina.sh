#!/bin/bash
set -eo pipefail
# This script demonstrates archive and create action on frameworks and libraries
#
# @author Boris Bielik

# Release dir path
OUTPUT_DIR_PATH=$1

if [[ -z $1 ]]; then
    echo "Output dir was not set. try to run ./scripts/create_xcframeworks.sh Products"
    exit 1;
fi

function archivePathSimulator {
  local DIR=${OUTPUT_DIR_PATH}/archives/"${1}-SIMULATOR"
  echo "${DIR}"
}

function archivePathDevice {
  local DIR=${OUTPUT_DIR_PATH}/archives/"${1}-DEVICE"
  echo "${DIR}"
}

function archivePathMac {
  local DIR=${OUTPUT_DIR_PATH}/archives/"${1}-MAC"
  echo "${DIR}"
}

# Archive takes 3 params
#
# 1st == SCHEME
# 2nd == destination
# 3rd == archivePath
function archive {
    echo "▸ Starts archiving the scheme: ${1} for destination: ${2};\n▸ Archive path: ${3}.xcarchive"
    xcodebuild archive \
    -workspace XCFrameworks.xcworkspace \
    -scheme ${1} \
    -destination "${2}" \
    -archivePath "${3}" \
    -derivedDataPath "${OUTPUT_DIR_PATH}/DerivedData" \
    SKIP_INSTALL=NO \
    BUILD_LIBRARY_FOR_DISTRIBUTION=YES | xcpretty

    # Static libraries: archive doesn't contain the .swiftmodule (public interface), so clients can't `import` the library.
    # Copy it next to the .a - `xcodebuild -create-xcframework -library` picks it up from there.
    # Has to happen right after each archive, the next archive wipes the ArchiveIntermediates folder.
    local LIBRARY_DIR="${3}.xcarchive/Products/usr/local/lib"
    if [[ -d "${LIBRARY_DIR}" ]] && ls "${LIBRARY_DIR}"/*.a > /dev/null 2>&1; then
      cp -R "${OUTPUT_DIR_PATH}"/DerivedData/Build/Intermediates.noindex/ArchiveIntermediates/${1}/BuildProductsPath/*/${1}.swiftmodule "${LIBRARY_DIR}/"
    fi
}

# Builds archive for iOS simulator & device + macOS
function buildArchive {
  SCHEME=${1}

  archive $SCHEME "generic/platform=iOS Simulator" $(archivePathSimulator $SCHEME)
  archive $SCHEME "generic/platform=iOS" $(archivePathDevice $SCHEME)
  archive $SCHEME "generic/platform=macOS" $(archivePathMac $SCHEME)
}

# Creates xc framework
function createXCFramework {
  FRAMEWORK_ARCHIVE_PATH_POSTFIX=".xcarchive/Products/Library/Frameworks"
  FRAMEWORK_SIMULATOR_DIR="$(archivePathSimulator $1)${FRAMEWORK_ARCHIVE_PATH_POSTFIX}"
  FRAMEWORK_DEVICE_DIR="$(archivePathDevice $1)${FRAMEWORK_ARCHIVE_PATH_POSTFIX}"
  FRAMEWORK_MAC_DIR="$(archivePathMac $1)${FRAMEWORK_ARCHIVE_PATH_POSTFIX}"
  xcodebuild -create-xcframework \
            -framework ${FRAMEWORK_SIMULATOR_DIR}/${1}.framework \
            -framework ${FRAMEWORK_DEVICE_DIR}/${1}.framework \
            -framework ${FRAMEWORK_MAC_DIR}/${1}.framework \
            -output ${OUTPUT_DIR_PATH}/xcframeworks/${1}.xcframework
}

### Static Libraries cant be turned into frameworks
function createXCFrameworkForStaticLibrary {

  LIBRARY_ARCHIVE_PATH_POSTFIX=".xcarchive/Products/usr/local/lib"
  LIBRARY_SIMULATOR_DIR="$(archivePathSimulator $1)${LIBRARY_ARCHIVE_PATH_POSTFIX}"
  LIBRARY_DEVICE_DIR="$(archivePathDevice $1)${LIBRARY_ARCHIVE_PATH_POSTFIX}"
  LIBRARY_MAC_DIR="$(archivePathMac $1)${LIBRARY_ARCHIVE_PATH_POSTFIX}"
  xcodebuild -create-xcframework \
            -library ${LIBRARY_SIMULATOR_DIR}/libStaticLibrary.a \
            -library ${LIBRARY_DEVICE_DIR}/libStaticLibrary.a \
            -library ${LIBRARY_MAC_DIR}/libStaticLibrary.a \
            -output ${OUTPUT_DIR_PATH}/xcframeworks/${1}.xcframework
}

echo "#####################"
echo "▸ Cleaning the dir: ${OUTPUT_DIR_PATH}"
rm -rf $OUTPUT_DIR_PATH

#### Static Library ####
LIBRARY=StaticLibrary

echo "▸ Archive $LIBRARY"
buildArchive ${LIBRARY}

echo "▸ Create $FRAMEWORK.xcframework"
createXCFrameworkForStaticLibrary ${LIBRARY}

#### Dynamic Framework ####

DYNAMIC_FRAMEWORK=DynamicFramework

echo "▸ Archive $DYNAMIC_FRAMEWORK"
buildArchive ${DYNAMIC_FRAMEWORK}

echo "▸ Create $DYNAMIC_FRAMEWORK.xcframework"
createXCFramework ${DYNAMIC_FRAMEWORK}
