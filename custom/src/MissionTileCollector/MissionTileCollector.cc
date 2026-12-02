#include "MissionTileCollector.h"

#include "LandingComplexItem.h"
#include "MissionController.h"
#include "QmlObjectListModel.h"
#include "SimpleMissionItem.h"
#include "VisualMissionItem.h"
#include "TransectStyleComplexItem.h"
#include "StructureScanComplexItem.h"
#include "QGCLoggingCategory.h"
#include "QGCMapPolygon.h"

#include <algorithm>
#include <climits>
#include <cmath>
#include <limits>

#if !GDAL_DISABLE
#include <ogr_geometry.h>
#include <ogr_spatialref.h>
#endif

QGC_LOGGING_CATEGORY(MissionTileCollectorLog, "FoxFour.MissionTileCollector")

#if !GDAL_DISABLE

namespace {

/// EPSG code of the slippy-map tile grid (Web Mercator)
constexpr int kTileGridEpsg = 3857;

using CoordTransformPtr = std::unique_ptr<OGRCoordinateTransformation>;

/// WGS84 lon/lat (GIS axis order) and the Web Mercator tile grid, plus transforms between them
struct TileGrid {
    OGRSpatialReference wgs84;
    OGRSpatialReference mercator;
    CoordTransformPtr   toMercator;
    CoordTransformPtr   toWgs84;
    double              origin = 0.0;   ///< half the projected world width, in mercator units
    bool                valid  = false;

    TileGrid()
    {
        wgs84.SetWellKnownGeogCS("WGS84");
        wgs84.SetAxisMappingStrategy(OAMS_TRADITIONAL_GIS_ORDER);
        if (mercator.importFromEPSG(kTileGridEpsg) != OGRERR_NONE) {
            qCWarning(MissionTileCollectorLog) << "Cannot load EPSG:" << kTileGridEpsg << "(PROJ database missing?)";
            return;
        }
        mercator.SetAxisMappingStrategy(OAMS_TRADITIONAL_GIS_ORDER);

        toMercator.reset(OGRCreateCoordinateTransformation(&wgs84, &mercator));
        toWgs84.reset(OGRCreateCoordinateTransformation(&mercator, &wgs84));
        if (!toMercator || !toWgs84) {
            qCWarning(MissionTileCollectorLog) << "Cannot create WGS84 <-> EPSG:" << kTileGridEpsg << "transformation";
            return;
        }

        // The tile grid spans the projected world: [-origin, origin] in both axes
        double x = 180.0;
        double y = 0.0;
        valid = toMercator->Transform(1, &x, &y) && x > 0.0;
        origin = x;
    }

    double tileSize(int zoom) const { return 2.0 * origin / std::ldexp(1.0, zoom); }

    /// Lon/lat of a tile-grid corner (integer x/y = tile edges)
    QGeoCoordinate corner(int x, int y, int zoom) const
    {
        const double size = tileSize(zoom);
        double mx = x * size - origin;
        double my = origin - y * size;
        if (!toWgs84->Transform(1, &mx, &my)) {
            return QGeoCoordinate();
        }
        return QGeoCoordinate(my, mx);
    }
};

OGRPolygon makeRect(double minX, double minY, double maxX, double maxY)
{
    OGRLinearRing ring;
    ring.addPoint(minX, minY);
    ring.addPoint(maxX, minY);
    ring.addPoint(maxX, maxY);
    ring.addPoint(minX, maxY);
    ring.closeRings();
    OGRPolygon poly;
    poly.addRing(&ring);
    return poly;
}

/// Buffers a WGS84 geometry by distanceM ground metres and returns it in the target SRS.
/// Buffering happens in an azimuthal equidistant projection centred on the geometry, so
/// distances are true metres regardless of latitude.
std::unique_ptr<OGRGeometry> bufferMeters(std::unique_ptr<OGRGeometry> geom, const OGRSpatialReference& wgs84,
                                          double distanceM, const OGRSpatialReference& target, double maxSegmentLength)
{
    OGREnvelope env;
    geom->getEnvelope(&env);

    OGRSpatialReference local;
    local.SetWellKnownGeogCS("WGS84");
    local.SetAE((env.MinY + env.MaxY) / 2.0, (env.MinX + env.MaxX) / 2.0, 0.0, 0.0);
    local.SetAxisMappingStrategy(OAMS_TRADITIONAL_GIS_ORDER);

    const CoordTransformPtr toLocal(OGRCreateCoordinateTransformation(&wgs84, &local));
    const CoordTransformPtr toTarget(OGRCreateCoordinateTransformation(&local, &target));
    if (!toLocal || !toTarget || geom->transform(toLocal.get()) != OGRERR_NONE) {
        return nullptr;
    }

    std::unique_ptr<OGRGeometry> buffered(geom->Buffer(distanceM));
    if (!buffered) {
        return nullptr;
    }
    // Densify so straight edges keep their true shape after reprojection
    (void) buffered->segmentize(maxSegmentLength);
    if (buffered->transform(toTarget.get()) != OGRERR_NONE) {
        return nullptr;
    }
    return buffered;
}

} // namespace

#endif // !GDAL_DISABLE

bool MissionTileCollector::isAvailable()
{
#if GDAL_DISABLE
    return false;
#else
    return OGRGeometryFactory::haveGEOS();
#endif
}

void MissionTileCollector::addFromMission(MissionController* mc)
{
    if (!mc || !mc->visualItems()) {
        return;
    }

    struct Jump {
        QGeoCoordinate from;
        int            targetSeq;
    };

    QList<QGeoCoordinate> path;
    QList<Jump>           jumps;
    QmlObjectListModel* items = mc->visualItems();

    for (int i = 0; i < items->count(); i++) {
        auto* item = items->value<VisualMissionItem*>(i);
        if (!item) {
            continue;
        }

        if (auto* transect = qobject_cast<TransectStyleComplexItem*>(item)) {
            // Survey / Corridor Scan: the actual flight lines plus the imaged area
            for (const QVariant& v : transect->visualTransectPoints()) {
                path.append(v.value<QGeoCoordinate>());
            }
            addPolygon(transect->surveyAreaPolygon()->coordinateList());
        } else if (auto* structure = qobject_cast<StructureScanComplexItem*>(item)) {
            addPolygon(structure->flightPolygon()->coordinateList());
            path.append(structure->coordinate());
            path.append(structure->exitCoordinate());
        } else if (auto* landing = qobject_cast<LandingComplexItem*>(item)) {
            // Fixed-wing / VTOL landing pattern: loiter (or approach point) -> touchdown
            path.append(landing->finalApproachCoordinate());
            path.append(landing->landingCoordinate());
            if (landing->useLoiterToAlt()->rawValue().toBool()) {
                addCircle(landing->finalApproachCoordinate(), landing->loiterRadius()->rawValue().toDouble());
            }
        } else if (item->specifiesCoordinate()) {
            if (item->isStandaloneCoordinate()) {
                // ROI etc.: not flown to, so don't connect it into the path
                addPath({ item->coordinate() });
            } else {
                // Planned home, takeoff, waypoints, land...
                path.append(item->coordinate());
            }

            // Loiter items: the plane circles around the waypoint. Radius 0 means the
            // firmware default, which isn't known here; the path corridor still covers it.
            auto* simple = qobject_cast<SimpleMissionItem*>(item);
            if (simple && simple->isLoiterItem()) {
                const double radius = simple->loiterRadius();
                if (std::isfinite(radius) && radius != 0.0) {
                    addCircle(item->coordinate(), radius);
                }
            }
        } else if (auto* simple = qobject_cast<SimpleMissionItem*>(item);
                   simple && simple->command() == MAV_CMD_DO_JUMP && !path.isEmpty()) {
            // DO_JUMP: the vehicle flies from its current position back to the target item.
            // In Plan view param1 holds the target's sequence number.
            jumps.append({ path.last(), static_cast<int>(simple->missionItem().param1()) });
        }
    }
    addPath(path);

    // Resolve jump legs once all items are known (targets may also lie ahead).
    // A target without a coordinate (e.g. a camera command) means the vehicle continues
    // to the next flown item, so take the first flown item at or after the target sequence.
    for (const Jump& jump : jumps) {
        for (int i = 0; i < items->count(); i++) {
            auto* item = items->value<VisualMissionItem*>(i);
            if (item && item->specifiesCoordinate() && !item->isStandaloneCoordinate()
                && item->lastSequenceNumber() >= jump.targetSeq) {
                addPath({ jump.from, item->coordinate() });
                break;
            }
        }
    }
}

void MissionTileCollector::addPath(const QList<QGeoCoordinate>& path)
{
    QList<QGeoCoordinate> valid;
    for (const QGeoCoordinate& c : path) {
        if (c.isValid()) {
            valid.append(c);
        }
    }
    if (!valid.isEmpty()) {
        _paths.append(valid);
    }
}

void MissionTileCollector::addPolygon(const QList<QGeoCoordinate>& polygon)
{
    if (polygon.size() >= 3) {
        _polygons.append(polygon);
    }
}

void MissionTileCollector::addCircle(const QGeoCoordinate& center, double radiusM)
{
    // Negative radius only encodes loiter direction (counter-clockwise)
    if (center.isValid() && std::isfinite(radiusM)) {
        _circles.append({ center, std::abs(radiusM) });
    }
}

#if GDAL_DISABLE

QList<QGCTile> MissionTileCollector::tiles(const Options& /*opt*/) const
{
    return {};
}

QGeoRectangle MissionTileCollector::tileBounds(const QList<QGCTile>& /*tiles*/)
{
    return QGeoRectangle();
}

#else

std::unique_ptr<OGRGeometry> MissionTileCollector::_coverage(const Options& opt, const OGRSpatialReference& target,
                                                             double maxSegmentLength) const
{
    OGRSpatialReference wgs84;
    wgs84.SetWellKnownGeogCS("WGS84");
    wgs84.SetAxisMappingStrategy(OAMS_TRADITIONAL_GIS_ORDER);

    OGRGeometryCollection parts;
    auto addPart = [&](std::unique_ptr<OGRGeometry> geom, double distanceM) {
        if (auto buffered = bufferMeters(std::move(geom), wgs84, distanceM, target, maxSegmentLength)) {
            parts.addGeometryDirectly(buffered.release());
        } else {
            qCWarning(MissionTileCollectorLog) << "Failed to buffer mission geometry";
        }
    };

    for (const QList<QGeoCoordinate>& path : _paths) {
        if (path.size() == 1) {
            addPart(std::make_unique<OGRPoint>(path.first().longitude(), path.first().latitude()), opt.pathBufferM);
        } else {
            auto line = std::make_unique<OGRLineString>();
            for (const QGeoCoordinate& c : path) {
                line->addPoint(c.longitude(), c.latitude());
            }
            addPart(std::move(line), opt.pathBufferM);
        }
    }

    for (const Circle& circle : _circles) {
        addPart(std::make_unique<OGRPoint>(circle.center.longitude(), circle.center.latitude()),
                circle.radiusM + opt.pathBufferM);
    }

    for (const QList<QGeoCoordinate>& polygon : _polygons) {
        OGRLinearRing ring;
        for (const QGeoCoordinate& c : polygon) {
            ring.addPoint(c.longitude(), c.latitude());
        }
        ring.closeRings();
        auto area = std::make_unique<OGRPolygon>();
        area->addRing(&ring);
        // Buffer() also repairs self-intersecting polygons
        addPart(std::move(area), opt.areaBufferM);
    }

    if (parts.IsEmpty()) {
        return nullptr;
    }
    return std::unique_ptr<OGRGeometry>(parts.UnaryUnion());
}

QList<QGCTile> MissionTileCollector::tiles(const Options& opt) const
{
    QList<QGCTile> result;

    if (!isAvailable()) {
        qCWarning(MissionTileCollectorLog) << "GDAL built without GEOS, cannot compute mission tiles";
        return result;
    }

    const TileGrid grid;
    if (!grid.valid) {
        return result;
    }

    const int    z        = opt.zoom;
    const int    n        = 1 << z;
    const double tileSize = grid.tileSize(z);

    const std::unique_ptr<OGRGeometry> coverage = _coverage(opt, grid.mercator, tileSize);
    if (!coverage || coverage->IsEmpty()) {
        return result;
    }

    auto column = [&](double x) { return qBound(0, int(std::floor((x + grid.origin) / tileSize)), n - 1); };
    auto row    = [&](double y) { return qBound(0, int(std::floor((grid.origin - y) / tileSize)), n - 1); };

    OGREnvelope env;
    coverage->getEnvelope(&env);

    for (int y = row(env.MaxY); y <= row(env.MinY); y++) {
        const double top    = grid.origin - y * tileSize;
        const double bottom = top - tileSize;

        // Clip the coverage to this tile row; only that piece needs per-tile tests
        const OGRPolygon strip = makeRect(env.MinX, bottom, env.MaxX, top);
        const std::unique_ptr<OGRGeometry> rowGeom(coverage->Intersection(&strip));
        if (!rowGeom || rowGeom->IsEmpty()) {
            continue;
        }

        OGREnvelope rowEnv;
        rowGeom->getEnvelope(&rowEnv);
        for (int x = column(rowEnv.MinX); x <= column(rowEnv.MaxX); x++) {
            const double left = x * tileSize - grid.origin;
            const OGRPolygon tile = makeRect(left, bottom, left + tileSize, top);
            if (rowGeom->Intersects(&tile)) {
                QGCTile t;
                t.x = x;
                t.y = y;
                t.z = z;
                result.append(t);
            }
        }
    }
    return result;
}

QGeoRectangle MissionTileCollector::tileBounds(const QList<QGCTile>& tiles)
{
    int maxZ = -1;
    for (const QGCTile& t : tiles) {
        maxZ = std::max(maxZ, t.z);
    }
    if (maxZ < 0) {
        return QGeoRectangle();
    }

    int x0 = INT_MAX, y0 = INT_MAX, x1 = INT_MIN, y1 = INT_MIN;
    for (const QGCTile& t : tiles) {
        if (t.z == maxZ) {
            x0 = std::min(x0, t.x); x1 = std::max(x1, t.x);
            y0 = std::min(y0, t.y); y1 = std::max(y1, t.y);
        }
    }

    const TileGrid grid;
    if (!grid.valid) {
        return QGeoRectangle();
    }

    const QGeoCoordinate topLeft     = grid.corner(x0, y0, maxZ);
    const QGeoCoordinate bottomRight = grid.corner(x1 + 1, y1 + 1, maxZ);
    if (!topLeft.isValid() || !bottomRight.isValid()) {
        return QGeoRectangle();
    }

    // Step just inside the outer tile edges so converting back to tile indices
    // (MrfGridWriter::long2tileX/lat2tileY) doesn't spill into the neighbouring tile
    constexpr double kInf = std::numeric_limits<double>::infinity();
    return QGeoRectangle(QGeoCoordinate(std::nextafter(topLeft.latitude(), -kInf),
                                        std::nextafter(topLeft.longitude(), kInf)),
                         QGeoCoordinate(std::nextafter(bottomRight.latitude(), kInf),
                                        std::nextafter(bottomRight.longitude(), -kInf)));
}

#endif // GDAL_DISABLE
