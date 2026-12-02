#pragma once

#include <QtCore/QList>
#include <QtPositioning/QGeoCoordinate>
#include <QtPositioning/QGeoRectangle>

#include <memory>

#include "QGCTile.h"

class MissionController;
class OGRGeometry;
class OGRSpatialReference;

// Collects the exact set of map tiles that lie under a mission:
//  - a corridor of pathBufferM metres around the flight path
//  - filled loiter circles (loiter radius + pathBufferM)
//  - the full interior of survey / corridor / structure-scan areas (+ areaBufferM)
// Geometry (projection, buffering, union, intersection) is done with GDAL/OGR + GEOS.
class MissionTileCollector
{
public:
    struct Options {
        int    zoom = 16;
        double pathBufferM = 150.0;   // half-width of the corridor around the flight path
        double areaBufferM = 50.0;    // extra margin around scan polygons
    };

    /// false when QGC is built without GDAL (GDAL_DISABLE) or GDAL lacks GEOS support
    static bool isAvailable();

    void addFromMission(MissionController* missionController);
    void addPath(const QList<QGeoCoordinate>& path);
    void addPolygon(const QList<QGeoCoordinate>& polygon);
    /// Filled disk of radiusM metres (e.g. a fixed-wing loiter); pathBufferM is added on top
    void addCircle(const QGeoCoordinate& center, double radiusM);

    /// Empty if !isAvailable()
    QList<QGCTile> tiles(const Options& opt) const;

    bool           isEmpty()     const { return _paths.isEmpty() && _polygons.isEmpty() && _circles.isEmpty(); }
    /// Bounding box of the given tiles at their highest zoom level. Invalid if !isAvailable().
    static QGeoRectangle tileBounds(const QList<QGCTile>& tiles);

private:
    struct Circle {
        QGeoCoordinate center;
        double         radiusM;
    };

    /// Buffered paths, circles and polygons, unioned, in the target SRS.
    /// Edges are densified to maxSegmentLength (target SRS units) before reprojection.
    std::unique_ptr<OGRGeometry> _coverage(const Options& opt, const OGRSpatialReference& target, double maxSegmentLength) const;

    QList<QList<QGeoCoordinate>> _paths;
    QList<QList<QGeoCoordinate>> _polygons;
    QList<Circle>                _circles;
};
