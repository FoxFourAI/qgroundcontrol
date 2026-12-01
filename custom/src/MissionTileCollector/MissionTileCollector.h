#pragma once

#include <QtCore/QList>
#include <QtPositioning/QGeoCoordinate>

#include "QGCTile.h"

class MissionController;

// Collects the exact set of map tiles that lie under a mission:
//  - a corridor of pathBufferM metres around the flight path
//  - the full interior of survey / corridor / structure-scan areas (+ areaBufferM)
class MissionTileCollector
{
public:
    struct Options {
        int    minZoom     = 16;
        int    maxZoom     = 16;
        double pathBufferM = 150.0;   // half-width of the corridor around the flight path
        double areaBufferM = 50.0;    // extra margin around scan polygons
    };

    void addFromMission(MissionController* missionController);
    void addPath(const QList<QGeoCoordinate>& path);
    void addPolygon(const QList<QGeoCoordinate>& polygon);

    QList<QGCTile> tiles(const Options& opt) const;

    bool           isEmpty()     const { return _paths.isEmpty() && _polygons.isEmpty(); }
    QGeoCoordinate topLeft()     const;   // bounding box, used only for the tile set's display rect
    QGeoCoordinate bottomRight() const;

private:
    QList<QList<QGeoCoordinate>> _paths;
    QList<QList<QGeoCoordinate>> _polygons;
};
