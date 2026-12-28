#pragma once

#include <QtQmlIntegration/QtQmlIntegration>

#include "SettingsGroup.h"

class FoxFourSettings : public SettingsGroup
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("")
public:
    FoxFourSettings(QObject* parent = nullptr);

    DEFINE_SETTING_NAME_GROUP()

    // minimal mode part
    DEFINE_SETTINGFACT(minimalMode)

    // connection settings
    DEFINE_SETTINGFACT(useFTP)
    DEFINE_SETTINGFACT(directVGM)
    DEFINE_SETTINGFACT(enableVGMDialect)
    DEFINE_SETTINGFACT(trackingRate)

    // deprecated
    DEFINE_SETTINGFACT(cacheVehicleParameters)

    // video settings
    DEFINE_SETTINGFACT(autoConfigureStream)
    DEFINE_SETTINGFACT(videoBGImage)
    DEFINE_SETTINGFACT(videoBGColor)
    DEFINE_SETTINGFACT(videoToolBarOverlap)
    DEFINE_SETTINGFACT(bitrateAutoConfigure)
    DEFINE_SETTINGFACT(bitrateMin)
    DEFINE_SETTINGFACT(bitrateMax)

    // map settings
    DEFINE_SETTINGFACT(showGPSTrajectory)
    DEFINE_SETTINGFACT(mapMatchingPointsCnt)
    DEFINE_SETTINGFACT(showDetections)
    DEFINE_SETTINGFACT(disableVehicleTracking)

    // shortcut settings
    DEFINE_SETTINGFACT(exposureMultiplier)

    // OSD settings
    DEFINE_SETTINGFACT(hudVisible)
    DEFINE_SETTINGFACT(hudOpacity)
    DEFINE_SETTINGFACT(hudColor)
    DEFINE_SETTINGFACT(fpiColor)
    DEFINE_SETTINGFACT(hudShadow)
    DEFINE_SETTINGFACT(hudCompass)
    DEFINE_SETTINGFACT(hudRoll)
    DEFINE_SETTINGFACT(hudSpeed)
    DEFINE_SETTINGFACT(hudSpeedSwap)
    DEFINE_SETTINGFACT(hudAltitude)
    DEFINE_SETTINGFACT(hudAltitudeSwap)
    DEFINE_SETTINGFACT(hudHorizon)
    DEFINE_SETTINGFACT(hudHorizonPitchGap)
    DEFINE_SETTINGFACT(hudHorizonBirdWidth)
    DEFINE_SETTINGFACT(hudHorizonPitchLength)
    DEFINE_SETTINGFACT(hudHorizonShowBird)
    DEFINE_SETTINGFACT(hudHorizonShowPitch)
    DEFINE_SETTINGFACT(hudHorMargins)
    DEFINE_SETTINGFACT(hudFpi)
    DEFINE_SETTINGFACT(hudLevel)
};
