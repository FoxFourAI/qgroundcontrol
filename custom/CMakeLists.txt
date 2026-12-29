# ============================================================================
# QGroundControl Custom Plugin Example
# Template for building custom QGroundControl plugins
# ============================================================================

message(STATUS "QGC: Adding Custom Plugin")

# Adding custom version for QGC
set(QGC_CUSTOM_VERSION "1.0.2" CACHE STRING "Custom version of QGC")

# ============================================================================
# Custom Android Package Template
# ============================================================================

if(ANDROID)
    set(CUSTOM_ANDROID_DIR "${CMAKE_SOURCE_DIR}/custom/android")
    if(EXISTS "${CUSTOM_ANDROID_DIR}")
        file(GLOB CUSTOM_ANDROID_FILES "${CUSTOM_ANDROID_DIR}/*")
        if(CUSTOM_ANDROID_FILES)
            message(STATUS "QGC: Custom Android package template found. Overlaying custom files...")
            set(DEFAULT_ANDROID_DIR "${CMAKE_SOURCE_DIR}/android")
            set(FINAL_ANDROID_DIR "${CMAKE_BINARY_DIR}/custom/android")

            file(COPY "${DEFAULT_ANDROID_DIR}/." DESTINATION "${FINAL_ANDROID_DIR}")

            execute_process(COMMAND ${CMAKE_COMMAND} -E copy_directory "${CUSTOM_ANDROID_DIR}" "${FINAL_ANDROID_DIR}")

            # Track changes to Android directories
            set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
                "${DEFAULT_ANDROID_DIR}/"
                "${CUSTOM_ANDROID_DIR}/"
            )

            set(QGC_ANDROID_PACKAGE_SOURCE_DIR "${FINAL_ANDROID_DIR}" CACHE PATH "Path to a custom Android package template" FORCE)
            message(STATUS "QGC: Android package template path will be set to: ${QGC_ANDROID_PACKAGE_SOURCE_DIR}")
        else()
            message(STATUS "QGC: Custom Android package template empty. Using default.")
        endif()
    else()
        message(STATUS "QGC: No custom Android package template found. Using default.")
    endif()
endif()

# ============================================================================
# Custom Resources and Import Paths
# ============================================================================
# Add custom Qt resources
list(APPEND CUSTOM_RESOURCES
    ${CMAKE_CURRENT_SOURCE_DIR}/custom.qrc
)
set(QGC_RESOURCES ${QGC_RESOURCES} ${CUSTOM_RESOURCES} CACHE STRING "Paths to .qrc Resources" FORCE)

# Add custom QML import path
set(QML_IMPORT_PATH ${QML_IMPORT_PATH} "${CMAKE_CURRENT_SOURCE_DIR}/res" CACHE STRING "Extra qml import paths" FORCE)

# ============================================================================
# Custom QML Module
# ============================================================================

qt_add_library(FoxFourModule STATIC)

# Set resource aliases for custom widgets
# deprecated method of setting aliases
# set_source_files_properties( PROPERTIES QT_RESOURCE_ALIAS CustomSimpleMessageDialog.qml)

# new method of setting aliases
qgc_set_qt_resource_alias(
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/FoxFourCustomSimpleMessageDialog.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/FoxFourCustomPopupDialog.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Toolbar/VioIndicatorPage.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/FoxFourControlPage.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/CopterConfiguratorPage.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusButton.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusDelayedButton.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusRadioButton.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusRect.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusLabel.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusColors.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/CustomButtonsList.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSD.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDLevel.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDCanvas.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDLadder.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDStyle.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDCompass.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDRoll.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDHorizon.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDFPI.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/CameraModel.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyView/ValueBar.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/ValueHistory.qml
    )

qt_add_qml_module(FoxFourModule
    URI FoxFour.Widgets
    VERSION 1.0
    RESOURCE_PREFIX /qml
    QML_FILES
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/FoxFourCustomSimpleMessageDialog.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/FoxFourCustomPopupDialog.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Toolbar/VioIndicatorPage.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/FoxFourControlPage.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/CopterConfiguratorPage.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusButton.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusDelayedButton.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusRadioButton.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusRect.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusLabel.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/StatusColors.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Control/CustomButtonsList.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSD.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDLevel.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDCanvas.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDLadder.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDStyle.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDCompass.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDRoll.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDHorizon.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/OnScreenDisplay/OSDFPI.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyViewVideo/CameraModel.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/FlyView/ValueBar.qml
        ${CMAKE_CURRENT_SOURCE_DIR}/res/Custom/ValueHistory.qml
    NO_PLUGIN
    SOURCES

)

# ============================================================================
# Custom Plugin Sources
# ============================================================================
set(CUSTOM_SOURCES
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FoxFourPlugin.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FoxFourPlugin.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AutoPilotPlugin/FoxFourAutoPilotPlugin.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AutoPilotPlugin/FoxFourAutoPilotPlugin.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin/FoxFourCopterFirmwarePlugin.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin/FoxFourCopterFirmwarePlugin.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin/FoxFourPlaneFirmwarePlugin.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin/FoxFourPlaneFirmwarePlugin.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin/FoxFourFirmwarePluginFactory.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin/FoxFourFirmwarePluginFactory.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Camera/FoxFourCameraControl.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Camera/FoxFourCameraControl.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Camera/FoxFourCameraManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Camera/FoxFourCameraManager.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ParameterSetter/ParameterSetter.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ParameterSetter/ParameterSetter.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/OnboardComputers/OnboardComputersManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/OnboardComputers/OnboardComputersManager.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/VioGpsComparer/VioGpsComparer.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/VioGpsComparer/VioGpsComparer.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/EKSources/EKSources.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/EKSources/EKSources.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ButtonList/ButtonList.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ButtonList/ButtonList.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MapMatching/MapMatching.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MapMatching/MapMatching.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MandatoryParameters/MandatoryParameters.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MandatoryParameters/MandatoryParameters.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Settings/FoxFourSettings.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Settings/FoxFourSettings.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Dialect/VGMDialect.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Dialect/VGMDialect.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/VioTrajectory/VioTrajectoryPoints.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/VioTrajectory/VioTrajectoryPoints.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterConfigurator.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterConfigurator.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterState.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterState.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterType.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterType.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterMission.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/CopterConfigurator/CopterMission.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ParameterMetaData/FoxFourParameterMetaData.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ParameterMetaData/FoxFourParameterMetaData.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AutoPilotWidget/AutoPilotWidget.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AutoPilotWidget/AutoPilotWidget.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/plugins/Plugin.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/StatusHandler/StatusHandler.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/StatusHandler/StatusHandler.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FtpComponentManager/FtpComponentManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FtpComponentManager/FtpComponentManager.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MissionTileCollector/MissionTileCollector.cc
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MissionTileCollector/MissionTileCollector.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MissionTileCollector/MissionTileController.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MissionTileCollector/MissionTileController.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/EKFStatusReportHandler/EKFStatusReportHandler.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/EKFStatusReportHandler/EKFStatusReportHandler.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/VideoSourceManager/VideoSourceManager.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/VideoSourceManager/VideoSourceManager.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Snapshot/SnapshotController.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Snapshot/SnapshotController.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Assistant/AssistantLinkController.h
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Assistant/AssistantLinkController.cpp
    CACHE INTERNAL "adding custom sources" FORCE
)

if(${QGC_ENABLE_GST_VIDEOSTREAMING})
    set(CUSTOM_SOURCES
        ${CUSTOM_SOURCES}
        ${CMAKE_CURRENT_SOURCE_DIR}/src/VideoReceiver/FoxFourGstVideoReceiver.h
        ${CMAKE_CURRENT_SOURCE_DIR}/src/VideoReceiver/FoxFourGstVideoReceiver.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/src/VideoReceiver/FoxFourSeiParser/FoxFourSeiParser.h
        ${CMAKE_CURRENT_SOURCE_DIR}/src/VideoReceiver/FoxFourSeiParser/FoxFourSeiParser.cpp
        CACHE INTERNAL "adding custom gstreamer" FORCE
    )
endif()
# ============================================================================
# Custom Build Configuration
# ============================================================================

# GDAL/OGR (+ GEOS) is used by MissionTileCollector; the feature is disabled when GDAL_DISABLE is ON.
# GLOBAL makes GDAL::GDAL visible outside this directory, where CUSTOM_LIBRARIES gets linked.
set(FOXFOUR_GDAL_LIBRARIES "")
set(FOXFOUR_GDAL_DISABLE 1)
if(NOT GDAL_DISABLE)
    find_package(GDAL CONFIG QUIET GLOBAL)
    if(NOT GDAL_FOUND)
        find_package(GDAL REQUIRED GLOBAL)
    endif()
    set(FOXFOUR_GDAL_LIBRARIES GDAL::GDAL)
    set(FOXFOUR_GDAL_DISABLE 0)
endif()

# Custom libraries to link
set(CUSTOM_LIBRARIES
    FoxFourModule
    ${FOXFOUR_GDAL_LIBRARIES}
    CACHE INTERNAL "" FORCE
)

# Custom include directories
set(CUSTOM_INCLUDE_DIRECTORIES
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/src/AutoPilotPlugin
    ${CMAKE_CURRENT_SOURCE_DIR}/src/FirmwarePlugin
    ${CMAKE_CURRENT_SOURCE_DIR}/src/MissionTileCollector
    ${CMAKE_CURRENT_SOURCE_DIR}/src/OnboardComputers
    ${CMAKE_CURRENT_SOURCE_DIR}/src/ParameterSetter
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Settings
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Snapshot
    ${CMAKE_CURRENT_SOURCE_DIR}/src/Assistant
    CACHE INTERNAL "" FORCE
)

# ============================================================================
# Getting version from git tag if available
# ============================================================================
if(GIT_FOUND)
    # Get the current Git tag
    execute_process(
        COMMAND ${GIT_EXECUTABLE} tag --sort=-version:refname
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
        OUTPUT_VARIABLE GIT_ALL_TAGS
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET
    )

    # Extract the first (latest) tag
    string(REGEX MATCH "^[^\n]+" GIT_TAG "${GIT_ALL_TAGS}")

    message(STATUS "GIT TAG IS: ${GIT_TAG}")

    # Get the full describe output (tag + commits + hash)
    execute_process(
        COMMAND ${GIT_EXECUTABLE} describe --tags --always --dirty
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
        OUTPUT_VARIABLE GIT_DESCRIBE
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET
    )

    # Get current commit hash
    execute_process(
        COMMAND ${GIT_EXECUTABLE} rev-parse --short HEAD
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
        OUTPUT_VARIABLE GIT_COMMIT_HASH
        OUTPUT_STRIP_TRAILING_WHITESPACE
        ERROR_QUIET
    )
else()
    set(GIT_TAG "unknown")
    set(GIT_DESCRIBE "unknown")
    set(GIT_COMMIT_HASH "unknown")
endif()

# Extract version from tag (assumes format like v1.2.3)
if(GIT_TAG MATCHES "^v?([0-9]+)\\.([0-9]+)\\.([0-9]+)")
    set(VERSION_MAJOR ${CMAKE_MATCH_1})
    set(VERSION_MINOR ${CMAKE_MATCH_2})
    set(VERSION_PATCH ${CMAKE_MATCH_3})
    message(STATUS "Setting QGC_CUSTOM_VERSION TO: ${VERSION_MAJOR}.${VERSION_MINOR}.${VERSION_PATCH}")
    set(QGC_CUSTOM_VERSION "${VERSION_MAJOR}.${VERSION_MINOR}.${VERSION_PATCH}" CACHE STRING "Custom version for QGC set to git tag" FORCE)
else()
    message(STATUS "Setting QGC_CUSTOM_VERSION TO: 0.0.0")
    set(QGC_CUSTOM_VERSION "0.0.0" CACHE STRING "Custom version for QGC set to default" FORCE)
endif()

message(STATUS "QGC_CUSTOM_VERSION: ${QGC_CUSTOM_VERSION}")
# Adding custom version for QGC
# set(QGC_CUSTOM_VERSION "1.0.2" CACHE STRING "Custom version of QGC")

# Custom compiler definitions
set(CUSTOM_DEFINITIONS
    QGC_CUSTOM_BUILD
    QGC_CUSTOM_VERSION="${QGC_CUSTOM_VERSION}"
    CUSTOMHEADER="FoxFourPlugin.h"
    CUSTOMCLASS=FoxFourPlugin
    GDAL_DISABLE=${FOXFOUR_GDAL_DISABLE}
    CACHE INTERNAL "setting custom definitions" FORCE
)
message(STATUS "CUSTOM_DEFINITIONS: ${CUSTOM_DEFINITIONS}")
# Custom Qt components required
set(CUSTOM_QT_COMPONENTS
    Core
    CACHE INTERNAL "adding custom components to qgc" FORCE
)

#Adding plugins from plugins subdirectory
file(GLOB PLUGIN_CANDIDATES RELATIVE ${CMAKE_CURRENT_SOURCE_DIR}/plugins ${CMAKE_CURRENT_SOURCE_DIR}/plugins/*)
foreach(PLUGIN_DIR ${PLUGIN_CANDIDATES})
    set(PLUGIN_PATH ${CMAKE_CURRENT_SOURCE_DIR}/plugins/${PLUGIN_DIR})

    # Only add it if it's a directory and contains a CMakeLists.txt
    if(IS_DIRECTORY ${PLUGIN_PATH} AND EXISTS ${PLUGIN_PATH}/CMakeLists.txt)
        message(STATUS "Adding plugin: ${PLUGIN_DIR}")
        add_subdirectory(${PLUGIN_PATH})
    endif()
endforeach()
