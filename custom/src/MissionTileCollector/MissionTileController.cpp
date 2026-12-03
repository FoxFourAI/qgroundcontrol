#include "MissionTileController.h"

#include <QtConcurrent/QtConcurrentRun>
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
    connect(&_watcher, &QFutureWatcher<Result>::finished, this, &MissionTileController::_onCalculated);
}

MissionTileController::~MissionTileController()
{
    _watcher.waitForFinished();
}

void MissionTileController::setZoom(int zoom)
{
    zoom = qBound(1, zoom, QGC_MAX_MAP_ZOOM);
    if (zoom != _options.zoom) {
        _options.zoom = zoom;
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

MissionTileController::Result MissionTileController::_compute(const MissionTileCollector& collector,
                                                             const MissionTileCollector::Options& opt)
{
    Result result;
    if (!collector.isEmpty()) {
        result.tiles = collector.tiles(opt);
        result.bounds = MissionTileCollector::tileBounds(result.tiles);
    }
    return result;
}

void MissionTileController::_setResult(const Result& result)
{
    _tiles = result.tiles;
    _topLeft = result.bounds.topLeft();
    _bottomRight = result.bounds.bottomRight();

    qCDebug(MissionTileControllerLog) << "Mission tiles:" << _tiles.size() << "map:" << _mapType
                                      << "zoom:" << _options.zoom;
    emit tilesChanged();
}

void MissionTileController::calculate(MissionController* missionController)
{
    if (!available()) {
        _setResult({});
        return;
    }

    if (_watcher.isRunning()) {
        // Coalesce: recompute once with the latest mission when the running job finishes
        _pendingController = missionController;
        return;
    }

    // Reading the mission touches QObjects, so collect on this thread; the geometry work runs on the pool
    MissionTileCollector collector;
    collector.addFromMission(missionController);
    _watcher.setFuture(QtConcurrent::run(&MissionTileController::_compute, collector, _options));
    emit calculatingChanged();
}

void MissionTileController::_onCalculated()
{
    _setResult(_watcher.result());

    if (MissionController* const pending = _pendingController.data()) {
        _pendingController.clear();
        calculate(pending);
        return;
    }
    emit calculatingChanged();
}

bool MissionTileController::startDownload(MissionController* missionController, const QString& name)
{
    if (!available()) {
        qCWarning(MissionTileControllerLog) << "Mission tile download unavailable: built without GDAL/GEOS";
        return false;
    }

    const QString mapType = (UrlFactory::getQtMapIdFromProviderType(_mapType) >= 0) ? _mapType : _currentMapType();

    // Synchronous: the download must use the tiles of the mission as it is right now
    MissionTileCollector collector;
    collector.addFromMission(missionController);
    _setResult(_compute(collector, _options));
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

    manager->startDownloadTiles(setName, mapType, _tiles,
                                _topLeft.longitude(), _topLeft.latitude(),
                                _bottomRight.longitude(), _bottomRight.latitude(),
                                _options.zoom, _options.zoom);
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
