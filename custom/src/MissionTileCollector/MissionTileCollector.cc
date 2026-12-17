#include "MissionTileCollector.h"

#include <algorithm>
#include <climits>
#include <cmath>
#include <functional>
#include <limits>

#include "LandingComplexItem.h"
#include "MissionController.h"
#include "QGCLoggingCategory.h"
#include "QGCMapPolygon.h"
#include "QmlObjectListModel.h"
#include "SimpleMissionItem.h"
#include "StructureScanComplexItem.h"
#include "TransectStyleComplexItem.h"
#include "VisualMissionItem.h"

#if !GDAL_DISABLE
#include <ogr_api.h>
#include <ogr_geometry.h>
#include <ogr_spatialref.h>
#endif

QGC_LOGGING_CATEGORY(MissionTileCollectorLog, "FoxFour.MissionTileCollector")

#if !GDAL_DISABLE

namespace {

/// EPSG code of the slippy-map tile grid (Web Mercator)
constexpr int kTileGridEpsg = 3857;

/// Path legs up to this length share one local projection. Longer legs get their own
/// projection centred on the leg midpoint, so the buffered leg follows the great circle.
/// Same threshold MissionLineView uses to switch to great-circle drawing.
constexpr double kMaxLocalLegM = 50000.0;

using CoordTransformPtr = std::unique_ptr<OGRCoordinateTransformation>;

/// WGS84 lon/lat (GIS axis order) and the Web Mercator tile grid, plus transforms between them
struct TileGrid
{
    OGRSpatialReference wgs84;
    OGRSpatialReference mercator;
    CoordTransformPtr toMercator;
    CoordTransformPtr toWgs84;
    double origin = 0.0;  ///< half the projected world width, in mercator units
    bool valid = false;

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

struct Jump
{
    QGeoCoordinate from;
    int targetSeq;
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
/// Buffering happens in an azimuthal equidistant projection centred on `center` (the
/// geometry's envelope centre if invalid), so distances are true metres regardless of latitude.
/// Geodesics through the centre are straight lines in that projection.
std::unique_ptr<OGRGeometry> bufferMeters(std::unique_ptr<OGRGeometry> geom, const OGRSpatialReference& wgs84,
                                          double distanceM, const OGRSpatialReference& target, double maxSegmentLength,
                                          QGeoCoordinate center = QGeoCoordinate())
{
    if (!center.isValid()) {
        OGREnvelope env;
        geom->getEnvelope(&env);
        center = QGeoCoordinate((env.MinY + env.MaxY) / 2.0, (env.MinX + env.MaxX) / 2.0);
    }

    OGRSpatialReference local;
    local.SetWellKnownGeogCS("WGS84");
    local.SetAE(center.latitude(), center.longitude(), 0.0, 0.0);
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

}  // namespace

#endif  // !GDAL_DISABLE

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

    QList<QGeoCoordinate> path;
    QList<Jump> jumps;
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
        } else if (auto* simple = qobject_cast<SimpleMissionItem*>(item)) {
            if (simple->command() == MAV_CMD_DO_JUMP && !path.isEmpty()) {
                // Jumps
                jumps.append({path.last(), static_cast<int>(simple->missionItem().param1())});
            } else if (item->specifiesCoordinate()) {
                if (simple->isLoiterItem()) {
                    // Loiter
                    const double radius = simple->loiterRadius();
                    if (std::isfinite(radius) && radius != 0.0) {
                        addCircle(item->coordinate(), radius);
                    }
                }

                if (item->isStandaloneCoordinate()) {
                    // ROI etc.: not flown to, so don't connect it into the path
                    addPath({item->coordinate()});
                } else {
                    // Planned home, takeoff, waypoints, land...
                    path.append(item->coordinate());
                }
            }
        } else if (item->specifiesCoordinate() && !item->isStandaloneCoordinate()) {
            // MissionSettingsItem (planned home / launch point): the path starts here
            path.append(item->coordinate());
        }
    }
    addPath(path);

    // Resolve jump legs once all items are known (targets may also lie ahead).
    // A target without a coordinate (e.g. a camera command) means the vehicle continues
    // to the next flown item, so take the first flown item at or after the target sequence.
    for (const Jump& jump : jumps) {
        for (int i = 0; i < items->count(); i++) {
            auto* item = items->value<VisualMissionItem*>(i);
            if (item && item->specifiesCoordinate() && !item->isStandaloneCoordinate() &&
                item->lastSequenceNumber() >= jump.targetSeq) {
                addPath({jump.from, item->coordinate()});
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
        _circles.append({center, std::abs(radiusM)});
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
    auto addPart = [&](std::unique_ptr<OGRGeometry> geom, double distanceM,
                       const QGeoCoordinate& center = QGeoCoordinate()) {
        if (auto buffered = bufferMeters(std::move(geom), wgs84, distanceM, target, maxSegmentLength, center)) {
            parts.addGeometryDirectly(buffered.release());
        } else {
            qCWarning(MissionTileCollectorLog) << "Failed to buffer mission geometry";
        }
    };

    auto lineOf = [](const QList<QGeoCoordinate>& coords) {
        auto line = std::make_unique<OGRLineString>();
        for (const QGeoCoordinate& c : coords) {
            line->addPoint(c.longitude(), c.latitude());
        }
        return line;
    };

    for (const QList<QGeoCoordinate>& path : _paths) {
        if (path.size() == 1) {
            addPart(std::make_unique<OGRPoint>(path.first().longitude(), path.first().latitude()), opt.pathBufferM);
            continue;
        }

        // Consecutive short legs are buffered together (one projection); a long leg is
        // buffered alone in a projection centred on its midpoint, where it is a straight
        // line, so the corridor follows the great circle like MissionLineView draws it.
        QList<QGeoCoordinate> run{path.first()};
        double runLengthM = 0.0;
        auto flushRun = [&]() {
            if (run.size() > 1) {
                addPart(lineOf(run), opt.pathBufferM);
            }
        };

        for (qsizetype i = 1; i < path.size(); i++) {
            const QGeoCoordinate& from = path[i - 1];
            const QGeoCoordinate& to = path[i];
            const double legM = from.distanceTo(to);

            if (legM > kMaxLocalLegM) {
                flushRun();
                const QGeoCoordinate mid = from.atDistanceAndAzimuth(legM / 2.0, from.azimuthTo(to));
                addPart(lineOf({from, to}), opt.pathBufferM, mid);
                run = {to};
                runLengthM = 0.0;
                continue;
            }
            if (runLengthM + legM > kMaxLocalLegM) {
                flushRun();
                run = {from};
                runLengthM = 0.0;
            }
            run.append(to);
            runLengthM += legM;
        }
        flushRun();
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
        addPart(std::move(area), opt.pathBufferM);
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

    const int z = opt.zoom;
    const int n = 1 << z;
    const double tileSize = grid.tileSize(z);

    const std::unique_ptr<OGRGeometry> coverage = _coverage(opt, grid.mercator, tileSize);
    if (!coverage || coverage->IsEmpty()) {
        return result;
    }

    auto column = [&](double x) { return qBound(0, int(std::floor((x + grid.origin) / tileSize)), n - 1); };
    auto row = [&](double y) { return qBound(0, int(std::floor((grid.origin - y) / tileSize)), n - 1); };

    OGREnvelope env;
    coverage->getEnvelope(&env);

    // Prepared geometry indexes the coverage edges, so each test is ~O(log n) instead of O(n)
    const OGRPreparedGeometryUniquePtr prepared(OGRCreatePreparedGeometry(OGRGeometry::ToHandle(coverage.get())));
    auto intersects = [&](OGRPolygon& rect) {
        return prepared ? OGRPreparedGeometryIntersects(prepared.get(), OGRGeometry::ToHandle(&rect))
                        : coverage->Intersects(&rect);
    };
    auto contains = [&](OGRPolygon& rect) {
        return prepared ? OGRPreparedGeometryContains(prepared.get(), OGRGeometry::ToHandle(&rect))
                        : coverage->Contains(&rect);
    };

    auto addRange = [&](int x0, int y0, int x1, int y1) {
        for (int y = y0; y < y1; y++) {
            for (int x = x0; x < x1; x++) {
                QGCTile t;
                t.x = x;
                t.y = y;
                t.z = z;
                result.append(t);
            }
        }
    };

    // Quadtree over tile index ranges [x0, x1) x [y0, y1): blocks outside the coverage are
    // dropped and blocks fully inside it are taken whole, so only boundary tiles are tested
    // individually. Cost scales with the coverage outline, not with its bounding box.
    std::function<void(int, int, int, int)> visit = [&](int x0, int y0, int x1, int y1) {
        OGRPolygon block = makeRect(x0 * tileSize - grid.origin, grid.origin - y1 * tileSize,
                                    x1 * tileSize - grid.origin, grid.origin - y0 * tileSize);
        if (!intersects(block)) {
            return;
        }
        if ((x1 - x0 == 1 && y1 - y0 == 1) || contains(block)) {
            addRange(x0, y0, x1, y1);
            return;
        }
        if (x1 - x0 >= y1 - y0) {
            const int xm = x0 + (x1 - x0) / 2;
            visit(x0, y0, xm, y1);
            visit(xm, y0, x1, y1);
        } else {
            const int ym = y0 + (y1 - y0) / 2;
            visit(x0, y0, x1, ym);
            visit(x0, ym, x1, y1);
        }
    };
    visit(column(env.MinX), row(env.MaxY), column(env.MaxX) + 1, row(env.MinY) + 1);

    std::sort(result.begin(), result.end(),
              [](const QGCTile& a, const QGCTile& b) { return (a.y != b.y) ? a.y < b.y : a.x < b.x; });
    return result;
}

QGeoRectangle MissionTileCollector::tileBounds(const QList<QGCTile>& tiles)
{
    const TileGrid grid;
    if (tiles.isEmpty() || !grid.valid) {
        return QGeoRectangle();
    }

    int zoom = tiles.first().z;
    int x0 = INT_MAX, y0 = INT_MAX, x1 = INT_MIN, y1 = INT_MIN;
    for (const QGCTile& t : tiles) {
        x0 = std::min(x0, t.x);
        x1 = std::max(x1, t.x);
        y0 = std::min(y0, t.y);
        y1 = std::max(y1, t.y);
    }

    const QGeoCoordinate topLeft = grid.corner(x0, y0, zoom);
    const QGeoCoordinate bottomRight = grid.corner(x1 + 1, y1 + 1, zoom);
    if (!topLeft.isValid() || !bottomRight.isValid()) {
        return QGeoRectangle();
    }

    // Step just inside the outer tile edges so converting back to tile indices
    // (MrfGridWriter::long2tileX/lat2tileY) doesn't spill into the neighbouring tile
    constexpr double kInf = std::numeric_limits<double>::infinity();
    return QGeoRectangle(
        QGeoCoordinate(std::nextafter(topLeft.latitude(), -kInf), std::nextafter(topLeft.longitude(), kInf)),
        QGeoCoordinate(std::nextafter(bottomRight.latitude(), kInf), std::nextafter(bottomRight.longitude(), -kInf)));
}

#endif  // GDAL_DISABLE
