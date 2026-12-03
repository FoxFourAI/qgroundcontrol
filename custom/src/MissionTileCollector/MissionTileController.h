#pragma once

#include <QtCore/QFutureWatcher>
#include <QtCore/QList>
#include <QtCore/QLoggingCategory>
#include <QtCore/QObject>
#include <QtCore/QPointer>
#include <QtPositioning/QGeoCoordinate>
#include <QtPositioning/QGeoRectangle>
#include <QtQmlIntegration/QtQmlIntegration>

#include "MissionTileCollector.h"
#include "QGCTile.h"

class MissionController;

Q_DECLARE_LOGGING_CATEGORY(MissionTileControllerLog)

/// Downloads offline map tiles covering the current mission (flight path corridor + scan areas)
/// instead of the whole bounding box. Exposed to QML as QGroundControl.corePlugin.missionTileController.
class MissionTileController : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("")
    Q_MOC_INCLUDE("MissionController.h")

    Q_PROPERTY(bool    available    READ available    CONSTANT)   ///< false when built without GDAL/GEOS; hide the UI
    Q_PROPERTY(int     zoom         READ zoom         WRITE setZoom         NOTIFY optionsChanged)
    Q_PROPERTY(double  pathBuffer   READ pathBuffer   WRITE setPathBuffer   NOTIFY optionsChanged)   ///< metres, half-width of the corridor around the path
    Q_PROPERTY(double  areaBuffer   READ areaBuffer   WRITE setAreaBuffer   NOTIFY optionsChanged)   ///< metres, margin around scan polygons
    Q_PROPERTY(int     tileCount    READ tileCount    NOTIFY tilesChanged)
    Q_PROPERTY(QString tileCountStr READ tileCountStr NOTIFY tilesChanged)
    Q_PROPERTY(QString tileSizeStr  READ tileSizeStr  NOTIFY tilesChanged)
    Q_PROPERTY(QString mapType      READ mapType      WRITE setMapType      NOTIFY mapTypeChanged)
    Q_PROPERTY(bool    calculating  READ calculating  NOTIFY calculatingChanged)   ///< tile list is being recomputed in the background

public:
    explicit MissionTileController(QObject* parent = nullptr);
    ~MissionTileController() override;

    /// Recomputes the tile list for the mission in the background using the current options.
    /// Calls made while a calculation is running are merged into a single re-run.
    Q_INVOKABLE void calculate(MissionController* missionController);

    /// Recomputes the tile list and queues an offline tile set download.
    /// @param name Tile set name; a unique "Mission_<timestamp>" name is generated if empty
    /// @return false if the mission has no coordinates / produced no tiles
    Q_INVOKABLE bool startDownload(MissionController* missionController, const QString& name = "");

    static bool available() { return MissionTileCollector::isAvailable(); }
    int    zoom()    const { return _options.zoom; }
    double pathBuffer() const { return _options.pathBufferM; }
    double areaBuffer() const { return _options.areaBufferM; }
    void   setZoom(int zoom);
    void   setPathBuffer(double meters);
    void   setAreaBuffer(double meters);
    QString mapType() const { return _mapType;}
    void setMapType(const QString& newType);

    int     tileCount()    const { return static_cast<int>(_tiles.size()); }
    QString tileCountStr() const;
    QString tileSizeStr()  const;
    bool    calculating()  const { return _watcher.isRunning(); }

signals:
    void optionsChanged();
    void tilesChanged();
    void mapTypeChanged();
    void calculatingChanged();

private:
    struct Result {
        QList<QGCTile> tiles;
        QGeoRectangle  bounds;
    };

    static QString _currentMapType();
    /// Pure computation, safe to run on a worker thread
    static Result  _compute(const MissionTileCollector& collector, const MissionTileCollector::Options& opt);
    void           _setResult(const Result& result);
    void           _onCalculated();

    QFutureWatcher<Result>      _watcher;
    QPointer<MissionController> _pendingController;   ///< set when calculate() was called while busy

    MissionTileCollector::Options _options;
    QList<QGCTile>                _tiles;
    QString                       _mapType;
    QGeoCoordinate                _topLeft;
    QGeoCoordinate                _bottomRight;
};


