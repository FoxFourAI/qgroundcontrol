#include "MissionTileController.h"

#include <QtCore/QDateTime>

#include "FlightMapSettings.h"
#include "MapProvider.h"
#include "MissionController.h"
#include "QGCFormat.h"
#include "QGCLoggingCategory.h"
#include "QGCMapEngineManager.h"
#include "QGCMapUrlEngine.h"
#include "SettingsManager.h"

QGC_LOGGING_CATEGORY(MissionTileControllerLog, "FoxFour.MissionTileController")

MissionTileController::MissionTileController(QObject* parent)
    : QObject(parent)
{
}

void MissionTileController::setMinZoom(int zoom)
{
    zoom = qBound(1, zoom, QGC_MAX_MAP_ZOOM);
    if (zoom != _options.minZoom) {
        _options.minZoom = zoom;
        emit optionsChanged();
    }
}

void MissionTileController::setMaxZoom(int zoom)
{
    zoom = qBound(1, zoom, QGC_MAX_MAP_ZOOM);
    if (zoom != _options.maxZoom) {
        _options.maxZoom = zoom;
        emit optionsChanged();
    }
}

void MissionTileController::setPathBuffer(double meters)
{
    meters = qMax(0.0, meters);
    if (!qFuzzyCompare(meters, _options.pathBufferM)) {
        _options.pathBufferM = meters;
        emit optionsChanged();
    }
}

void MissionTileController::setAreaBuffer(double meters)
{
    meters = qMax(0.0, meters);
    if (!qFuzzyCompare(meters, _options.areaBufferM)) {
        _options.areaBufferM = meters;
        emit optionsChanged();
    }
}



QString MissionTileController::tileCountStr() const
{
    return QGC::numberToString(static_cast<quint64>(_tiles.size()));
}

QString MissionTileController::tileSizeStr() const
{
    return QGC::bigSizeToString(static_cast<quint64>(_tiles.size()) * UrlFactory::averageSizeForType(_mapType));
}

QString MissionTileController::_currentMapType()
{
    FlightMapSettings* const settings = SettingsManager::instance()->flightMapSettings();
    return settings->mapProvider()->rawValue().toString() + QStringLiteral(" ") + settings->mapType()->rawValue().toString();
}

void MissionTileController::calculate(MissionController* missionController)
{
    _tiles.clear();
    _topLeft = QGeoCoordinate();
    _bottomRight = QGeoCoordinate();

    MissionTileCollector collector;
    collector.addFromMission(missionController);

    if (!collector.isEmpty()) {
        MissionTileCollector::Options opt = _options;
        if (opt.minZoom > opt.maxZoom) {
            std::swap(opt.minZoom, opt.maxZoom);
        }
        _tiles = collector.tiles(opt);
        _topLeft = collector.topLeft();
        _bottomRight = collector.bottomRight();
    }

    qCDebug(MissionTileControllerLog) << "Mission tiles:" << _tiles.size() << "map:" << _mapType
                                      << "zoom:" << _options.minZoom << "-" << _options.maxZoom;
    emit tilesChanged();
}

bool MissionTileController::startDownload(MissionController* missionController, const QString& name)
{
    const QString mapType = (UrlFactory::getQtMapIdFromProviderType(_mapType) >= 0) ? _mapType : _currentMapType();
    calculate(missionController);
    if (_tiles.isEmpty()) {
        qCWarning(MissionTileControllerLog) << "Mission has no coordinates, nothing to download";
        return false;
    }

    QGCMapEngineManager* const manager = QGCMapEngineManager::instance();

    QString setName = name.trimmed();
    if (setName.isEmpty()) {
        setName = QStringLiteral("Mission_") + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_hhmmss"));
    }
    const QString baseName = setName;
    for (int i = 2; manager->findName(setName); i++) {
        setName = QStringLiteral("%1 (%2)").arg(baseName).arg(i);
    }

    manager->startDownloadTiles(setName, _mapType, _tiles,
                                _topLeft.longitude(), _topLeft.latitude(),
                                _bottomRight.longitude(), _bottomRight.latitude(),
                                qMin(_options.minZoom, _options.maxZoom), qMax(_options.minZoom, _options.maxZoom));
    return true;
}

void MissionTileController::setMapType(const QString& newType)
{
    if (newType == _mapType) {
        return;
    }
    _mapType = newType;
    emit mapTypeChanged();
    emit tilesChanged();   // tileSizeStr depends on the map type
}
