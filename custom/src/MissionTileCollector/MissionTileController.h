#pragma once

#include <QtCore/QList>
#include <QtCore/QLoggingCategory>
#include <QtCore/QObject>
#include <QtPositioning/QGeoCoordinate>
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

    Q_PROPERTY(int     minZoom      READ minZoom      WRITE setMinZoom      NOTIFY optionsChanged)
    Q_PROPERTY(int     maxZoom      READ maxZoom      WRITE setMaxZoom      NOTIFY optionsChanged)
    Q_PROPERTY(double  pathBuffer   READ pathBuffer   WRITE setPathBuffer   NOTIFY optionsChanged)   ///< metres, half-width of the corridor around the path
    Q_PROPERTY(double  areaBuffer   READ areaBuffer   WRITE setAreaBuffer   NOTIFY optionsChanged)   ///< metres, margin around scan polygons
    Q_PROPERTY(int     tileCount    READ tileCount    NOTIFY tilesChanged)
    Q_PROPERTY(QString tileCountStr READ tileCountStr NOTIFY tilesChanged)
    Q_PROPERTY(QString tileSizeStr  READ tileSizeStr  NOTIFY tilesChanged)
    Q_PROPERTY(QString mapType      READ mapType      WRITE setMapType      NOTIFY mapTypeChanged)

public:
    explicit MissionTileController(QObject* parent = nullptr);

    /// Recomputes the tile list for the mission using the current options and map type
    Q_INVOKABLE void calculate(MissionController* missionController);

    /// Recomputes the tile list and queues an offline tile set download.
    /// @param name Tile set name; a unique "Mission_<timestamp>" name is generated if empty
    /// @return false if the mission has no coordinates / produced no tiles
    Q_INVOKABLE bool startDownload(MissionController* missionController, const QString& name = "");

    int    minZoom()    const { return _options.minZoom; }
    int    maxZoom()    const { return _options.maxZoom; }
    double pathBuffer() const { return _options.pathBufferM; }
    double areaBuffer() const { return _options.areaBufferM; }
    void   setMinZoom(int zoom);
    void   setMaxZoom(int zoom);
    void   setPathBuffer(double meters);
    void   setAreaBuffer(double meters);
    QString mapType() const { return _mapType;}
    void setMapType(const QString& newType);

    int     tileCount()    const { return static_cast<int>(_tiles.size()); }
    QString tileCountStr() const;
    QString tileSizeStr()  const;

signals:
    void optionsChanged();
    void tilesChanged();
    void mapTypeChanged();

private:
    static QString _currentMapType();

    MissionTileCollector::Options _options;
    QList<QGCTile>                _tiles;
    QString                       _mapType;
    QGeoCoordinate                _topLeft;
    QGeoCoordinate                _bottomRight;
};


