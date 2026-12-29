#include "AssistantLinkController.h"

#include <QtCore/QDateTime>
#include <QtCore/QJsonDocument>
#include <QtCore/QRandomGenerator>
#include <QtCore/QSettings>
#include <QtCore/QUrl>
#include <QtGui/QClipboard>
#include <QtGui/QDesktopServices>
#include <QtGui/QGuiApplication>
#include <QtNetwork/QHostInfo>
#include <QtNetwork/QNetworkReply>
#include <QtNetwork/QNetworkRequest>
#include <QtPositioning/QGeoCoordinate>

#include <cmath>

#include "Fact.h"
#include "MultiVehicleManager.h"
#include "QGCLoggingCategory.h"
#include "Vehicle.h"

QGC_LOGGING_CATEGORY(FoxFourAssistantLog, "FoxFour.Assistant")

namespace {

constexpr const char* kSettingsUrlKey = "FoxFour/AssistantServerUrl";
constexpr const char* kSettingsSessionKey = "FoxFour/AssistantSessionId";
constexpr const char* kDefaultServerUrl = "http://foxfour-performance:8095";
constexpr int kPushIntervalMs = 100;      // 10 Hz lightweight JSON pose push
constexpr int kConfirmTimeoutMs = 2500;   // Drop green confirmation if no HTTP 200 ACK in 2.5 s

QString generateSessionId()
{
    const QString envSid = qEnvironmentVariable("QGC_ASSISTANT_SESSION").trimmed();
    if (!envSid.isEmpty()) {
        return envSid;
    }
    QString user = qEnvironmentVariable("USER").trimmed();
    if (user.isEmpty()) {
        user = qEnvironmentVariable("USERNAME").trimmed();
    }
    if (user.isEmpty()) {
        user = QStringLiteral("pilot");
    }
    // Clean URL-safe slug: <user>-<HHMMSS>-<4hex> so each forwarding run has its own shareable /live/<sess-id> URL
    QString cleanUser;
    for (const QChar c : user.toLower()) {
        if (c.isLetterOrNumber() || c == QLatin1Char('-') || c == QLatin1Char('_')) {
            cleanUser.append(c);
        }
    }
    if (cleanUser.isEmpty()) {
        cleanUser = QStringLiteral("pilot");
    }
    const QString ts = QDateTime::currentDateTimeUtc().toString(QStringLiteral("HHmmss"));
    const quint32 rnd = QRandomGenerator::global()->bounded(0x10000);
    return QStringLiteral("%1-%2-%3").arg(cleanUser, ts, QString::number(rnd, 16).rightJustified(4, QLatin1Char('0')));
}

}  // namespace

AssistantLinkController::AssistantLinkController(QObject* parent) : QObject(parent)
{
    QSettings settings;
    const QString envUrl = qEnvironmentVariable("QGC_ASSISTANT_URL").trimmed();
    _serverUrl = !envUrl.isEmpty()
                     ? envUrl
                     : settings.value(kSettingsUrlKey, QString::fromLatin1(kDefaultServerUrl)).toString().trimmed();
    if (_serverUrl.isEmpty()) {
        _serverUrl = QString::fromLatin1(kDefaultServerUrl);
    }

    _sessionId = settings.value(kSettingsSessionKey, QString()).toString().trimmed();
    if (_sessionId.isEmpty()) {
        _sessionId = generateSessionId();
    }
    _liveUrl = _normalizedBaseUrl() + QStringLiteral("/live/") + _sessionId;

    _pushTimer.setInterval(kPushIntervalMs);
    (void) connect(&_pushTimer, &QTimer::timeout, this, &AssistantLinkController::_onTick);

    _watchdogTimer.setInterval(500);
    (void) connect(&_watchdogTimer, &QTimer::timeout, this, &AssistantLinkController::_onWatchdog);
}

QString AssistantLinkController::_normalizedBaseUrl() const
{
    QString u = _serverUrl.trimmed();
    while (u.endsWith(QLatin1Char('/'))) {
        u.chop(1);
    }
    if (!u.startsWith(QStringLiteral("http://")) && !u.startsWith(QStringLiteral("https://"))) {
        u.prepend(QStringLiteral("http://"));
    }
    return u;
}

void AssistantLinkController::setServerUrl(const QString& url)
{
    const QString trimmed = url.trimmed();
    if (trimmed.isEmpty() || trimmed == _serverUrl) {
        return;
    }
    _serverUrl = trimmed;
    QSettings settings;
    settings.setValue(kSettingsUrlKey, _serverUrl);
    emit configChanged();
    if (_enabled) {
        _pingHealth();
    }
}

void AssistantLinkController::setSessionId(const QString& id)
{
    const QString trimmed = id.trimmed();
    if (trimmed.isEmpty() || trimmed == _sessionId) {
        return;
    }
    _sessionId = trimmed;
    QSettings settings;
    settings.setValue(kSettingsSessionKey, _sessionId);
    emit configChanged();
}

void AssistantLinkController::setEnabled(bool on)
{
    if (_enabled == on) {
        return;
    }
    _enabled = on;
    _requestInFlight = false;
    if (_enabled) {
        _rxPoses = 0;
        // Mint a fresh unique session ID on every forwarding start (unless pinned via QGC_ASSISTANT_SESSION)
        _sessionId = generateSessionId();
        _liveUrl = _normalizedBaseUrl() + QStringLiteral("/live/") + _sessionId;
        emit configChanged();
        _setLinkState(QStringLiteral("connecting"), false, QStringLiteral("Connecting to Assistant..."));
        _pingHealth();
        _pushTimer.start();
        _watchdogTimer.start();
    } else {
        _pushTimer.stop();
        _watchdogTimer.stop();
        _setLinkState(QStringLiteral("off"), false, QStringLiteral("Assistant OFF"));
    }
}

void AssistantLinkController::toggle()
{
    setEnabled(!_enabled);
}

void AssistantLinkController::openLiveUrl()
{
    if (_liveUrl.isEmpty()) {
        return;
    }
    copyLiveUrl();
    QDesktopServices::openUrl(QUrl(_liveUrl));
}

void AssistantLinkController::copyLiveUrl()
{
    if (_liveUrl.isEmpty()) {
        return;
    }
    if (QClipboard* cb = QGuiApplication::clipboard()) {
        cb->setText(_liveUrl);
    }
}

void AssistantLinkController::_setLinkState(const QString& newState, bool isConfirmed, const QString& text)
{
    if (_state == newState && _confirmed == isConfirmed && _statusText == text) {
        return;
    }
    _state = newState;
    _confirmed = isConfirmed;
    _statusText = text;
    emit stateChanged();
}

void AssistantLinkController::_pingHealth()
{
    const QUrl url(_normalizedBaseUrl() + QStringLiteral("/api/health"));
    QNetworkRequest req(url);
    req.setTransferTimeout(2000);
    QNetworkReply* reply = _nam.get(req);
    (void) connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        reply->deleteLater();
        if (!_enabled) {
            return;
        }
        const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (reply->error() != QNetworkReply::NoError || code != 200) {
            _setLinkState(QStringLiteral("error"), false,
                          QStringLiteral("Assistant unreachable (%1)").arg(reply->errorString()));
            return;
        }
        const QJsonObject obj = QJsonDocument::fromJson(reply->readAll()).object();
        const QJsonObject cap = obj.value(QStringLiteral("capacity")).toObject();
        if (!cap.isEmpty() && !cap.value(QStringLiteral("admitting_sessions")).toBool(true)) {
            const QString reason = cap.value(QStringLiteral("reject_reason")).toString();
            _setLinkState(QStringLiteral("rejected"), false,
                          reason.isEmpty() ? QStringLiteral("Assistant server at capacity") : reason);
            return;
        }
        _lastConfirmTimer.restart();
        if (!MultiVehicleManager::instance()->activeVehicle()) {
            _setLinkState(QStringLiteral("connected"), true,
                          QStringLiteral("Assistant ready (waiting for vehicle GPS)"));
        }
    });
}

void AssistantLinkController::_onTick()
{
    if (!_enabled || _requestInFlight) {
        return;
    }
    _pushActiveVehiclePose();
}

void AssistantLinkController::_onWatchdog()
{
    if (!_enabled || !_confirmed) {
        return;
    }
    if (_lastConfirmTimer.isValid() && _lastConfirmTimer.elapsed() > kConfirmTimeoutMs) {
        _setLinkState(QStringLiteral("error"), false, QStringLiteral("Assistant ACK timeout (>2.5s)"));
    }
}

void AssistantLinkController::_pushActiveVehiclePose()
{
    Vehicle* vehicle = MultiVehicleManager::instance()->activeVehicle();
    if (!vehicle) {
        return;
    }
    const QGeoCoordinate coord = vehicle->coordinate();
    if (!coord.isValid() || (std::abs(coord.latitude()) < 1e-5 && std::abs(coord.longitude()) < 1e-5)) {
        return;
    }

    const double altAgl = vehicle->altitudeRelative() ? vehicle->altitudeRelative()->rawValue().toDouble() : 160.0;
    const double rollDeg = vehicle->roll() ? vehicle->roll()->rawValue().toDouble() : 0.0;
    const double pitchDeg = vehicle->pitch() ? vehicle->pitch()->rawValue().toDouble() : 0.0;
    const double hdgDeg = vehicle->heading() ? vehicle->heading()->rawValue().toDouble() : 0.0;
    const double speedMs = vehicle->groundSpeed() ? vehicle->groundSpeed()->rawValue().toDouble() : 0.0;
    const double yawDeg = std::fmod(90.0 - hdgDeg + 540.0, 360.0) - 180.0;

    QJsonObject payload;
    payload.insert(QStringLiteral("session_id"), _sessionId);
    payload.insert(QStringLiteral("operator"), _sessionId);
    payload.insert(QStringLiteral("source"), QStringLiteral("qgc_assistant_link"));
    payload.insert(QStringLiteral("lat"), coord.latitude());
    payload.insert(QStringLiteral("lon"), coord.longitude());
    payload.insert(QStringLiteral("alt_agl_m"), std::isfinite(altAgl) ? altAgl : 160.0);
    payload.insert(QStringLiteral("roll_deg"), std::isfinite(rollDeg) ? rollDeg : 0.0);
    payload.insert(QStringLiteral("pitch_deg"), std::isfinite(pitchDeg) ? pitchDeg : 0.0);
    payload.insert(QStringLiteral("yaw_deg"), std::isfinite(yawDeg) ? yawDeg : 0.0);
    payload.insert(QStringLiteral("hdg_deg"), std::isfinite(hdgDeg) ? hdgDeg : 0.0);
    payload.insert(QStringLiteral("gimbal_pitch_deg"), -24.0);
    payload.insert(QStringLiteral("speed_ms"), std::isfinite(speedMs) ? speedMs : 0.0);

    const QUrl url(_normalizedBaseUrl() + QStringLiteral("/api/ingest/pose"));
    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setTransferTimeout(1500);

    _requestInFlight = true;
    QNetworkReply* reply = _nam.post(req, QJsonDocument(payload).toJson(QJsonDocument::Compact));
    (void) connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        _requestInFlight = false;
        reply->deleteLater();
        if (!_enabled) {
            return;
        }
        const int code = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        const QByteArray body = reply->readAll();
        const QJsonObject obj = QJsonDocument::fromJson(body).object();

        if (code == 503) {
            const QString reason = obj.value(QStringLiteral("reason")).toString();
            _setLinkState(QStringLiteral("rejected"), false,
                          reason.isEmpty() ? QStringLiteral("Server at capacity — active sessions protected") : reason);
            return;
        }
        if (reply->error() != QNetworkReply::NoError || code != 200 || !obj.value(QStringLiteral("ok")).toBool(false)) {
            _setLinkState(QStringLiteral("error"), false,
                          QStringLiteral("Assistant link error (HTTP %1)").arg(code));
            return;
        }

        _rxPoses = obj.value(QStringLiteral("rx_poses")).toInt(_rxPoses + 1);
        const QString srvUrl = obj.value(QStringLiteral("live_url")).toString().trimmed();
        if (!srvUrl.isEmpty()) {
            _liveUrl = srvUrl;
        } else {
            _liveUrl = _normalizedBaseUrl() + QStringLiteral("/live/") + _sessionId;
        }
        _lastConfirmTimer.restart();
        _setLinkState(QStringLiteral("connected"), true,
                      QStringLiteral("Assistant LIVE · %1 (rx %2)").arg(_sessionId).arg(_rxPoses));
    });
}

void AssistantLinkController::forwardSnapshot(const QString& filename, const QByteArray& jpegBytes,
                                              const QJsonObject& meta)
{
    if (!_enabled || filename.isEmpty() || jpegBytes.isEmpty()) {
        return;
    }
    QJsonObject payload;
    payload.insert(QStringLiteral("session_id"), _sessionId);
    payload.insert(QStringLiteral("filename"), filename);
    payload.insert(QStringLiteral("image_b64"), QString::fromLatin1(jpegBytes.toBase64()));
    payload.insert(QStringLiteral("meta"), meta);

    const QUrl url(_normalizedBaseUrl() + QStringLiteral("/api/ingest/snapshot"));
    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/json"));
    req.setTransferTimeout(5000);
    QNetworkReply* reply = _nam.post(req, QJsonDocument(payload).toJson(QJsonDocument::Compact));
    (void) connect(reply, &QNetworkReply::finished, reply, &QNetworkReply::deleteLater);
}
