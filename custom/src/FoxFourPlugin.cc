#include "FoxFourPlugin.h"

#include <QmlObjectListModel.h>
#include <QtCore/QApplicationStatic>
#include <QtQml/QQmlApplicationEngine>
#include <QtQml/QQmlFile>

#include "FactValueGrid.h"
#include "InstrumentValueData.h"
#include "MandatoryParameters/MandatoryParameters.h"
#include "QGCLoggingCategory.h"
#include "QGCPalette.h"

// Plugin system.
#include "custom/plugins/Plugin.h"
#ifdef SNS_ENABLE
#include "SinePlugin.h"
#endif

QGC_LOGGING_CATEGORY(FoxFourPluginLog, "FoxFour.Plugin")

Q_APPLICATION_STATIC(FoxFourPlugin, _customPluginInstance);

FoxFourPlugin::FoxFourPlugin(QObject* parent) : QGCCorePlugin(parent)
{
    QCoreApplication::setApplicationName("FoxFour-QGroundControl");
    _options = new QGCOptions(this);
    _parameterSetter = new ParameterSetter(this);
    _mandatoryParameters = new MandatoryParameters(this);
    _missionTileController = new MissionTileController(this);
    _videoSourceManager = new VideoSourceManager(this);
    _snapshotController = new SnapshotController(this);
    _assistantLinkController = new AssistantLinkController(this);
    _version = QString(QGC_CUSTOM_VERSION);
    _showAdvancedUI = true;
    (void) connect(this, &FoxFourPlugin::showAdvancedUIChanged, this, &FoxFourPlugin::_advancedChanged);

#ifdef SNS_ENABLE
    _plugins.append(new SinePlugin());
#endif
}

FoxFourPlugin::~FoxFourPlugin()
{
    for (auto* plugin : _plugins) {
        delete plugin;
    }
}

QGCCorePlugin* FoxFourPlugin::instance()
{
    return _customPluginInstance();
}

void FoxFourPlugin::init()
{
    for (auto* plugin : _plugins) {
        plugin->init();
    }
}

void FoxFourPlugin::factValueGridCreateDefaultSettings(FactValueGrid* factValueGrid)
{
    factValueGrid->setFontSize(FactValueGrid::LargeFontSize);
    (void) factValueGrid->appendColumn();
    (void) factValueGrid->appendColumn();
    (void) factValueGrid->appendColumn();
    (void) factValueGrid->appendColumn();
    (void) factValueGrid->appendColumn();
    (void) factValueGrid->appendRow();

    int rowIndex = 0;
    // first column
    QmlObjectListModel* column = factValueGrid->columns()->value<QmlObjectListModel*>(0);

    InstrumentValueData* value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "GroundSpeed");
    value->setText("Ground Spd.");
    value->setShowUnits(true);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "ThrottlePct");
    value->setText("Throttle");
    value->setShowUnits(true);

    // second column
    rowIndex = 0;
    column = factValueGrid->columns()->value<QmlObjectListModel*>(1);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "AltitudeRelative");
    value->setText("Alt(Rel)");
    value->setShowUnits(true);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "ClimbRate");
    value->setText("Climb Rate");
    value->setShowUnits(true);

    // third column
    rowIndex = 0;
    column = factValueGrid->columns()->value<QmlObjectListModel*>(2);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "FlightTime");
    value->setText("Flight Time");
    value->setShowUnits(true);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "RangeFinderDist");
    value->setText("Range finder");
    value->setShowUnits(true);

    // fourth column
    rowIndex = 0;
    column = factValueGrid->columns()->value<QmlObjectListModel*>(3);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "Roll");
    value->setText("Roll");
    value->setShowUnits(true);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Vehicle", "Pitch");
    value->setText("Pitch");
    value->setShowUnits(true);

    // fifth column
    rowIndex = 0;
    column = factValueGrid->columns()->value<QmlObjectListModel*>(3);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Battery0", "Voltage");
    value->setText("Voltage");
    value->setShowUnits(true);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Battery0", "Current");
    value->setText("Current");
    value->setShowUnits(true);

    // sixth column
    rowIndex = 0;
    column = factValueGrid->columns()->value<QmlObjectListModel*>(4);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Clock", "CurrentTime");
    value->setText("Time");
    value->setShowUnits(true);
    value = column->value<InstrumentValueData*>(rowIndex++);
    value->setFact("Clock", "CurrentDate");
    value->setText("Date");
    value->setShowUnits(true);
}

void FoxFourPlugin::cleanup()
{
    for (auto* plugin : _plugins) {
        plugin->cleanup();
    }

    // TODO: figure out, why removing interceptor crashes the QGC
    // if (_qmlEngine) {
    //     _qmlEngine->removeUrlInterceptor(reinterpret_cast<QQmlAbstractUrlInterceptor*>(_selector));
    // }

    delete _selector;
}

MandatoryParameters* FoxFourPlugin::mandatoryParameters()
{
    return _mandatoryParameters;
}

void FoxFourPlugin::_advancedChanged(bool changed)
{
    // Firmware Upgrade page is only show in Advanced mode
    emit _options->showFirmwareUpgradeChanged(changed);
}

VideoReceiver* FoxFourPlugin::createVideoReceiver(QObject* parent)
{
#ifdef QGC_GST_STREAMING
    // return QGCCorePlugin::createVideoReceiver(parent);
    FoxFourGstVideoReceiver* receiver = new FoxFourGstVideoReceiver(parent);
    connect(receiver, &FoxFourGstVideoReceiver::timestampReceived, this,
            [this](quint64 ts) { _latestKlvTimestamp = ts; });
    connect(receiver, &FoxFourGstVideoReceiver::seiTelemetryReceived, this,
            [this](const F4Sei::Telemetry& telemetry, quint64 /*ts*/) { _latestSeiTimestamp = telemetry.encoderPts; });
    return receiver;
#elif defined(QGC_QT_STREAMING)
    return QtMultimediaReceiver::createVideoReceiver(parent);
#else
    return nullptr;
#endif
}

ParameterSetter* FoxFourPlugin::parameterSetter()
{
    return _parameterSetter;
}

QQmlApplicationEngine* FoxFourPlugin::createQmlApplicationEngine(QObject* parent)
{
    _qmlEngine = QGCCorePlugin::createQmlApplicationEngine(parent);
    // TODO: Investigate _qmlEngine->setExtraSelectors({"custom"})
    _selector = new CustomOverrideInterceptor();
    _selector->setPlugins(_plugins);
    _qmlEngine->addUrlInterceptor(_selector);
    _qmlEngine->addImageProvider(QStringLiteral("f4snapshot"),
                                 new SnapshotImageProvider(_snapshotController->imageStore()));

    for (auto* plugin : _plugins) {
        plugin->attachToQmlEngine(_qmlEngine);
    }

    return _qmlEngine;
}

void FoxFourPlugin::paletteOverride(const QString& colorName, QGCPalette::PaletteColorInfo_t& colorInfo)
{
    if (colorName == QStringLiteral("window")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#090A0B");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#090A0B");
    } else if (colorName == QStringLiteral("windowTransparent")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#ccffffff");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#ccffffff");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#cc222222");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#cc222222");
    } else if (colorName == QStringLiteral("windowShadeLight")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#8E97A1");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#76808A");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#515A64");
    } else if (colorName == QStringLiteral("windowShade")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#EFF1F3");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#EFF1F3");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#212529");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#212529");
    } else if (colorName == QStringLiteral("windowShadeDark")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#D5DBE0");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#D5DBE0");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#131517");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#131517");
    } else if (colorName == QStringLiteral("text")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("windowTransparentText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("warningText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#DC2F02");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#DC2F02");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#E04403");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#E04403");
    } else if (colorName == QStringLiteral("button")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#626270");
    } else if (colorName == QStringLiteral("buttonBorder")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#EFF1F3");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#AAB3BB");
    } else if (colorName == QStringLiteral("buttonText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#B8C0C7");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("buttonHighlight")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#F4F6F8");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#F07005");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#2E343A");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#F07005");
    } else if (colorName == QStringLiteral("buttonHighlightText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#17191C");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#17191C");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#000000");
    } else if (colorName == QStringLiteral("primaryButton")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#7FDBFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#7FDBFF");
    } else if (colorName == QStringLiteral("primaryButtonText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#17191C");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#17191C");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#000000");
    } else if (colorName == QStringLiteral("textField")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("textFieldText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#6A737D");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#000000");
    } else if (colorName == QStringLiteral("mapButton")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#000000");
    } else if (colorName == QStringLiteral("mapButtonHighlight")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#F48C06");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#F48C06");
    } else if (colorName == QStringLiteral("mapIndicator")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#F48C06");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#F48C06");
    } else if (colorName == QStringLiteral("mapIndicatorChild")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#5B6671");
    } else if (colorName == QStringLiteral("colorGreen")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#255C2C");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#255C2C");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#69CB06");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#69CB06");
    } else if (colorName == QStringLiteral("colorYellow")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#9EF01A");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#9EF01A");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#CCFF33");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#CCFF33");
    } else if (colorName == QStringLiteral("colorYellowGreen")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#319900");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#319900");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#69CB06");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#69CB06");
    } else if (colorName == QStringLiteral("colorOrange")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#F99B06");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#F99B06");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#FAA307");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FAA307");
    } else if (colorName == QStringLiteral("colorRed")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#DC2F02");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#DC2F02");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#E85D04");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#E85D04");
    } else if (colorName == QStringLiteral("colorGrey")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#6A737D");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#6A737D");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#DEE2E6");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#DEE2E6");
    } else if (colorName == QStringLiteral("colorBlue")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#1F66E5");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#1F66E5");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#4D8DFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#4D8DFF");
    } else if (colorName == QStringLiteral("alertBackground")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#FFBA08");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#FFBA08");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#FFBA08");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFBA08");
    } else if (colorName == QStringLiteral("alertBorder")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#6A737D");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#6A737D");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#6A737D");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#6A737D");
    } else if (colorName == QStringLiteral("alertText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#000000");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#000000");
    } else if (colorName == QStringLiteral("missionItemEditor")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#F8F9FA");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#5B6671");
    } else if (colorName == QStringLiteral("toolStripHoverColor")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#444C55");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#5B6671");
    } else if (colorName == QStringLiteral("statusFailedText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("statusPassedText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("statusPendingText")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#AAB3BB");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    } else if (colorName == QStringLiteral("toolbarBackground")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#00ffffff");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#00ffffff");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#00222222");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#00222222");
    } else if (colorName == QStringLiteral("toolbarDivider")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#00000000");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#00000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#00000000");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#00000000");
    } else if (colorName == QStringLiteral("groupBorder")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#C9D0D6");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#C9D0D6");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#5B6671");
    } else if (colorName == QStringLiteral("brandingPurple")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#133E7C");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#133E7C");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#133E7C");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#133E7C");
    } else if (colorName == QStringLiteral("brandingBlue")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#7FDBFF");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#7FDBFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#1F66E5");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#1F66E5");
    } else if (colorName == QStringLiteral("toolStripFGColor")) {
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupDisabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Light][QGCPalette::ColorGroupEnabled] = QColor("#5B6671");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupDisabled] = QColor("#FFFFFF");
        colorInfo[QGCPalette::Dark][QGCPalette::ColorGroupEnabled] = QColor("#FFFFFF");
    }
}

quint64 FoxFourPlugin::latestAvailableTimestamp()
{
    if (_latestKlvTimestamp || _latestSeiTimestamp) {
        return _latestKlvTimestamp > _latestSeiTimestamp ? _latestKlvTimestamp : _latestSeiTimestamp;
    }
    return 0;
}

/*===========================================================================*/

CustomOverrideInterceptor::CustomOverrideInterceptor() : QQmlAbstractUrlInterceptor() {}

QUrl CustomOverrideInterceptor::intercept(const QUrl& url, QQmlAbstractUrlInterceptor::DataType type)
{
    for (auto* plugin : _plugins) {
        QUrl newUrl = plugin->resourceIntercept(url, type);
        if (newUrl != url) {
            return newUrl;
        }
    }

    switch (type) {
        case QQmlAbstractUrlInterceptor::QmlFile:
        case QQmlAbstractUrlInterceptor::UrlString:
            if (url.scheme() == QStringLiteral("qrc")) {
                const QString origPath = url.path();
                const QString overrideRes = QStringLiteral(":/Custom%1").arg(origPath);
                if (QFile::exists(overrideRes)) {
                    const QString relPath = overrideRes.mid(2);
                    QUrl result;
                    result.setScheme(QStringLiteral("qrc"));
                    result.setPath('/' + relPath);
                    return result;
                }
            }
            break;
        default:
            break;
    }

    return url;
}
