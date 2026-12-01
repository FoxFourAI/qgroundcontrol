#include "MissionTileCollector.h"

#include "MissionController.h"
#include "QmlObjectListModel.h"
#include "VisualMissionItem.h"
#include "TransectStyleComplexItem.h"
#include "StructureScanComplexItem.h"
#include "QGCMapPolygon.h"

#include <QtCore/QSet>
#include <QtCore/QtMath>

#include <algorithm>
#include <cmath>

namespace {

constexpr double kEarthCircumferenceM = 40075016.686;
constexpr double kHalfTileDiagonal    = 0.70710678;   // in tile units

struct TilePt { double x; double y; };

// Web-Mercator (slippy map) coordinates in fractional tile units at zoom z
TilePt toTile(const QGeoCoordinate& c, int z)
{
    const double n      = std::ldexp(1.0, z);
    const double lat    = qBound(-85.05112878, c.latitude(), 85.05112878);
    const double latRad = qDegreesToRadians(lat);
    return {
        (c.longitude() + 180.0) / 360.0 * n,
        (1.0 - std::log(std::tan(latRad) + 1.0 / std::cos(latRad)) / M_PI) / 2.0 * n
    };
}

double metersPerTile(double latDeg, int z)
{
    return kEarthCircumferenceM * std::cos(qDegreesToRadians(latDeg)) / std::ldexp(1.0, z);
}

double distPointSegment(TilePt p, TilePt a, TilePt b)
{
    const double dx = b.x - a.x, dy = b.y - a.y;
    const double len2 = dx * dx + dy * dy;
    double t = len2 > 0.0 ? ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2 : 0.0;
    t = qBound(0.0, t, 1.0);
    const double cx = a.x + t * dx - p.x;
    const double cy = a.y + t * dy - p.y;
    return std::sqrt(cx * cx + cy * cy);
}

bool pointInPolygon(TilePt p, const QList<TilePt>& poly)
{
    bool inside = false;
    for (int i = 0, j = poly.size() - 1; i < poly.size(); j = i++) {
        if (((poly[i].y > p.y) != (poly[j].y > p.y)) &&
            (p.x < (poly[j].x - poly[i].x) * (p.y - poly[i].y) / (poly[j].y - poly[i].y) + poly[i].x)) {
            inside = !inside;
        }
    }
    return inside;
}

inline quint64 packKey(int x, int y) { return (quint64(quint32(x)) << 32) | quint32(y); }

} // namespace

void MissionTileCollector::addFromMission(MissionController* mc)
{
    if (!mc || !mc->visualItems()) {
        return;
    }

    QList<QGeoCoordinate> path;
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
        } else if (item->specifiesCoordinate()) {
            if (item->isStandaloneCoordinate()) {
                // ROI etc.: not flown to, so don't connect it into the path
                addPath({ item->coordinate() });
            } else {
                // Planned home, takeoff, waypoints, land...
                path.append(item->coordinate());
            }
        }
    }
    addPath(path);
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

QList<QGCTile> MissionTileCollector::tiles(const Options& opt) const
{
    QList<QGCTile> result;

    const int     n = 1 << opt.zoom;
    QSet<quint64> marked;

    auto mark = [&](int x, int y) {
        if (x >= 0 && x < n && y >= 0 && y < n) {
            marked.insert(packKey(x, y));
        }
    };

            // Marks every tile that can be within bufTiles of segment a-b
    auto markSegment = [&](TilePt a, TilePt b, double bufTiles) {
        const double reach = bufTiles + kHalfTileDiagonal;
        const int x0 = int(std::floor(std::min(a.x, b.x) - reach));
        const int x1 = int(std::floor(std::max(a.x, b.x) + reach));
        const int y0 = int(std::floor(std::min(a.y, b.y) - reach));
        const int y1 = int(std::floor(std::max(a.y, b.y) + reach));
        for (int x = x0; x <= x1; x++) {
            for (int y = y0; y <= y1; y++) {
                if (distPointSegment({ x + 0.5, y + 0.5 }, a, b) <= reach) {
                    mark(x, y);
                }
            }
        }
    };

            // Flight path corridors
    for (const auto& path : _paths) {
        const double buf = opt.pathBufferM / metersPerTile(path.first().latitude(), opt.zoom);
        QList<TilePt> pts;
        for (const QGeoCoordinate& c : path) {
            pts.append(toTile(c, opt.zoom));
        }
        if (pts.size() == 1) {
            markSegment(pts[0], pts[0], buf);
        }
        for (int i = 1; i < pts.size(); i++) {
            markSegment(pts[i - 1], pts[i], buf);
        }
    }

            // Scan areas: edges (with margin) + filled interior
    for (const auto& poly : _polygons) {
        const double buf = opt.areaBufferM / metersPerTile(poly.first().latitude(), opt.zoom);
        QList<TilePt> pts;
        double minX = 1e18, maxX = -1e18, minY = 1e18, maxY = -1e18;
        for (const QGeoCoordinate& c : poly) {
            const TilePt p = toTile(c, opt.zoom);
            pts.append(p);
            minX = std::min(minX, p.x); maxX = std::max(maxX, p.x);
            minY = std::min(minY, p.y); maxY = std::max(maxY, p.y);
        }
        for (int i = 0; i < pts.size(); i++) {
            markSegment(pts[i], pts[(i + 1) % pts.size()], buf);
        }
        for (int x = int(std::floor(minX)); x <= int(std::floor(maxX)); x++) {
            for (int y = int(std::floor(minY)); y <= int(std::floor(maxY)); y++) {
                if (pointInPolygon({ x + 0.5, y + 0.5 }, pts)) {
                    mark(x, y);
                }
            }
        }
    }

    for (quint64 k : marked) {
        QGCTile tile;
        tile.x = int(k >> 32);
        tile.y = int(k & 0xFFFFFFFFu);
        tile.z = opt.zoom;
        result.append(tile);
    }
    return result;
}

QGeoCoordinate fromTile(double x, double y, int z)
{
    const double n = std::ldexp(1.0, z);
    return QGeoCoordinate(qRadiansToDegrees(std::atan(std::sinh(M_PI * (1.0 - 2.0 * y / n)))),
                          x / n * 360.0 - 180.0);
}

QGeoRectangle MissionTileCollector::tileBounds(const QList<QGCTile> &tiles)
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

            // Stay a hair inside the outer tile edges so converting back to tile indices
            // (MrfGridWriter::long2tileX/lat2tileY) doesn't spill into the next tile
    constexpr double kInset = 1e-6;
    return QGeoRectangle(fromTile(x0 + kInset, y0 + kInset, maxZ),
                         fromTile(x1 + 1 - kInset, y1 + 1 - kInset, maxZ));
}
