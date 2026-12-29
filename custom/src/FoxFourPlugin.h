/****************************************************************************
 *
 * (c) 2009-2024 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include <QtCore/QTranslator>
#include <QtQml/QQmlAbstractUrlInterceptor>

#include "QGCCorePlugin.h"
#include "QGCOptions.h"

#ifdef QGC_GST_STREAMING
#include "VideoReceiver/FoxFourGstVideoReceiver.h"
#endif

#include "Assistant/AssistantLinkController.h"
#include "MandatoryParameters/MandatoryParameters.h"
#include "MissionTileCollector/MissionTileController.h"
#include "ParameterSetter/ParameterSetter.h"
#include "Snapshot/SnapshotController.h"
#include "VideoSourceManager/VideoSourceManager.h"
class Plugin;
class QQmlApplicationEngine;
Q_DECLARE_LOGGING_CATEGORY(FoxFourLog)

class FoxFourPlugin : public QGCCorePlugin
{
    Q_OBJECT
    Q_PROPERTY(QString version MEMBER _version)
    Q_PROPERTY(ParameterSetter* parameterSetter READ parameterSetter MEMBER _parameterSetter)
    Q_PROPERTY(MandatoryParameters* mandatoryParameters READ mandatoryParameters MEMBER _mandatoryParameters)
    Q_PROPERTY(MissionTileController* missionTileController READ missionTileController CONSTANT)
    Q_PROPERTY(VideoSourceManager* videoSourceManager READ videoSourceManager CONSTANT)
    Q_PROPERTY(SnapshotController* snapshotController READ snapshotController CONSTANT)
    Q_PROPERTY(AssistantLinkController* assistantLinkController READ assistantLinkController CONSTANT)
public:
    explicit FoxFourPlugin(QObject* parent = nullptr);
    ~FoxFourPlugin();
    static QGCCorePlugin* instance();
    void init() final;
    void factValueGridCreateDefaultSettings(FactValueGrid* factValueGrid) override;
    void cleanup() final;

    QGCOptions* options() final { return _options; }

    MandatoryParameters* mandatoryParameters();
    VideoReceiver* createVideoReceiver(QObject* parent) override;

    ParameterSetter* parameterSetter();

    MissionTileController* missionTileController() { return _missionTileController; }

    VideoSourceManager* videoSourceManager() { return _videoSourceManager; }

    SnapshotController* snapshotController() { return _snapshotController; }

    AssistantLinkController* assistantLinkController() { return _assistantLinkController; }

    QQmlApplicationEngine* createQmlApplicationEngine(QObject* parent) final;
    void paletteOverride(const QString& colorName, QGCPalette::PaletteColorInfo_t& colorInfo) override;

    quint64 latestAvailableTimestamp();

    quint64 latestKlvTimestamp() { return _latestKlvTimestamp; }

    quint64 latestSeiTimestamp() { return _latestSeiTimestamp; }

private slots:
    void _advancedChanged(bool advanced);

private:
    ParameterSetter* _parameterSetter = nullptr;
    QString _version = "0.0.0";
    QGCOptions* _options = nullptr;
    QQmlApplicationEngine* _qmlEngine = nullptr;
    class CustomOverrideInterceptor* _selector = nullptr;
    QVariantList _customSettingsList;  // Not to be mixed up with QGCCorePlugin implementation
    MandatoryParameters* _mandatoryParameters = nullptr;
    MissionTileController* _missionTileController = nullptr;
    VideoSourceManager* _videoSourceManager = nullptr;
    SnapshotController* _snapshotController = nullptr;
    AssistantLinkController* _assistantLinkController = nullptr;
    QList<Plugin*> _plugins;
    quint64 _latestKlvTimestamp = 0;
    quint64 _latestSeiTimestamp = 0;
};

/*===========================================================================*/

class CustomOverrideInterceptor : public QQmlAbstractUrlInterceptor
{
public:
    CustomOverrideInterceptor();

    void setPlugins(QList<Plugin*> plugins) { _plugins = plugins; }

    QUrl intercept(const QUrl& url, QQmlAbstractUrlInterceptor::DataType type) final;

private:
    QList<Plugin*> _plugins;
};
