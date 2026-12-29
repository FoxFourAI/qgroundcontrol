#include "SnapshotController.h"

#include <QtCore/QDateTime>
#include <QtCore/QDir>
#include <QtCore/QFile>
#include <QtCore/QJsonDocument>
#include <QtCore/QSettings>
#include <QtCore/QStandardPaths>
#include <QtCore/QUrl>
#include <QtGui/QPainter>
#include <QtGui/QPen>
#include <QtNetwork/QHostInfo>

#include <algorithm>
#include <cmath>
#include <cstring>

#include "AppSettings.h"
#include "Fact.h"
#include "FoxFourAutoPilotPlugin.h"
#include "LinkInterface.h"
#include "MavlinkCameraControlInterface.h"
#include "MultiVehicleManager.h"
#include "OnboardComputersManager.h"
#include "ParameterManager.h"
#include "QGCCameraManager.h"
#include "QGCLoggingCategory.h"
#include "SettingsManager.h"
#include "TCPLink.h"
#include "UDPLink.h"
#include "Vehicle.h"
#include "VehicleLinkManager.h"
#include "VideoSettings.h"

QGC_LOGGING_CATEGORY(FoxFourSnapshotLog, "FoxFour.Snapshot")

namespace {

constexpr char kMagic[4] = {'F', '4', 'S', 'N'};
constexpr quint8 kMsgReq = 1;
constexpr quint8 kMsgChunk = 2;
constexpr quint8 kMsgNack = 3;
constexpr quint8 kMsgAck = 4;
constexpr quint8 kMsgSelect = 5;
constexpr quint8 kMsgSelAck = 6;
constexpr int kChunkHdrSize = 36;
constexpr int kMaxNackIndices = 400;

constexpr const char* kSettingsHostKey = "FoxFour/SnapshotTargetHost";
constexpr const char* kSettingsPortKey = "FoxFour/SnapshotTargetPort";

template <typename T>
void putLe(char* dst, T v)
{
    std::memcpy(dst, &v, sizeof(T));
}

template <typename T>
T getLe(const char* src)
{
    T v{};
    std::memcpy(&v, src, sizeof(T));
    return v;
}

}  // namespace

/*===========================================================================*/

SnapshotImageProvider::SnapshotImageProvider(std::shared_ptr<SnapshotImageStore> store)
    : QQuickImageProvider(QQuickImageProvider::Image), _store(std::move(store))
{}

QImage SnapshotImageProvider::requestImage(const QString& id, QSize* size, const QSize& requestedSize)
{
    QImage img;
    if (_store) {
        QMutexLocker lock(&_store->mutex);
        if (id.startsWith(QStringLiteral("confirm"))) {
            img = _store->confirmImage;
        } else {
            img = _store->snapshotImage;
        }
    }
    if (size) {
        *size = img.size();
    }
    if (!img.isNull() && requestedSize.isValid() && !requestedSize.isEmpty()) {
        return img.scaled(requestedSize, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return img;
}

/*===========================================================================*/

SnapshotController::SnapshotController(QObject* parent)
    : QObject(parent), _imageStore(std::make_shared<SnapshotImageStore>()), _socket(new QUdpSocket(this))
{
    QSettings settings;
    const QString envHost = qEnvironmentVariable("QGC_SNAPSHOT_HOST").trimmed();
    const QString envPort = qEnvironmentVariable("QGC_SNAPSHOT_PORT").trimmed();
    _targetHost = !envHost.isEmpty() ? envHost : settings.value(kSettingsHostKey, QString()).toString().trimmed();
    bool okPort = false;
    const int parsedEnvPort = envPort.toInt(&okPort);
    _targetPort = (okPort && parsedEnvPort > 0 && parsedEnvPort <= 65535)
                      ? parsedEnvPort
                      : settings.value(kSettingsPortKey, 5601).toInt();

    _socket->bind(QHostAddress::AnyIPv4, 0, QUdpSocket::ShareAddress);
    connect(_socket, &QUdpSocket::readyRead, this, &SnapshotController::_onReadyRead);

    _reqRetryTimer.setInterval(350);
    connect(&_reqRetryTimer, &QTimer::timeout, this, &SnapshotController::_onReqRetryTimeout);

    _nackTimer.setInterval(120);
    connect(&_nackTimer, &QTimer::timeout, this, &SnapshotController::_onNackTimeout);

    _selectRetryTimer.setInterval(250);
    connect(&_selectRetryTimer, &QTimer::timeout, this, &SnapshotController::_onSelectRetryTimeout);

    _ageTimer.setInterval(200);
    connect(&_ageTimer, &QTimer::timeout, this, &SnapshotController::_onAgeTimeout);

    _confirmHideTimer.setSingleShot(true);
    _confirmHideTimer.setInterval(4500);
    connect(&_confirmHideTimer, &QTimer::timeout, this, &SnapshotController::_onConfirmHideTimeout);
}

void SnapshotController::setTargetHost(const QString& host)
{
    const QString trimmed = host.trimmed();
    if (_targetHost == trimmed) {
        return;
    }
    _targetHost = trimmed;
    QSettings settings;
    settings.setValue(kSettingsHostKey, _targetHost);
    emit targetChanged();
}

void SnapshotController::setTargetPort(int port)
{
    port = std::clamp(port, 1, 65535);
    if (_targetPort == port) {
        return;
    }
    _targetPort = port;
    QSettings settings;
    settings.setValue(kSettingsPortKey, _targetPort);
    emit targetChanged();
}

void SnapshotController::setJpegQuality(int quality)
{
    quality = std::clamp(quality, 10, 95);
    if (_jpegQuality == quality) {
        return;
    }
    _jpegQuality = quality;
    emit targetChanged();
}

int SnapshotController::_effectiveJpegQuality() const
{
    if (auto* mvm = MultiVehicleManager::instance()) {
        if (Vehicle* v = mvm->activeVehicle()) {
            if (auto* pm = v->parameterManager()) {
                int vgmId = -1;
                if (auto* plugin = qobject_cast<FoxFourAutoPilotPlugin*>(v->autopilotPlugin())) {
                    if (auto* ocm = plugin->onboardComputersManager()) {
                        vgmId = ocm->currentComputerComponent();
                    }
                }
                const QString paramName = QStringLiteral("VID_SNAP_QUAL");
                if (vgmId > 0 && pm->parameterExists(vgmId, paramName)) {
                    return std::clamp(pm->getParameter(vgmId, paramName)->rawValue().toInt(), 10, 95);
                }
                for (int compId : pm->componentIds()) {
                    if (pm->parameterExists(compId, paramName)) {
                        return std::clamp(pm->getParameter(compId, paramName)->rawValue().toInt(), 10, 95);
                    }
                }
            }
        }
    }
    return std::clamp(_jpegQuality, 10, 95);
}

QString SnapshotController::effectiveTargetHost() const
{
    if (!_targetHost.isEmpty()) {
        return _targetHost;
    }

    // 1. Check active vehicle's primary TCP or UDP link target host(s)
    if (auto* mvm = MultiVehicleManager::instance()) {
        if (Vehicle* v = mvm->activeVehicle()) {
            if (auto* vlm = v->vehicleLinkManager()) {
                if (SharedLinkInterfacePtr link = vlm->primaryLink().lock()) {
                    if (const auto* tcpCfg = qobject_cast<const TCPConfiguration*>(link->linkConfiguration().get())) {
                        const QString h = tcpCfg->host().trimmed();
                        if (!h.isEmpty() && h != QStringLiteral("0.0.0.0")) {
                            return h;
                        }
                    }
                    if (const auto* cfg = qobject_cast<const UDPConfiguration*>(link->linkConfiguration().get())) {
                        for (const auto& client : cfg->targetHosts()) {
                            if (client && !client->address.isNull() && !client->address.isLoopback()) {
                                return client->address.toString();
                            }
                        }
                        for (const QString& entry : cfg->hostList()) {
                            const QString h = entry.section(':', 0, 0).trimmed();
                            if (!h.isEmpty() && h != QStringLiteral("0.0.0.0")) {
                                return h;
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. Check VideoSettings RTSP / UDP URL host
    if (auto* sm = SettingsManager::instance()) {
        if (auto* vs = sm->videoSettings()) {
            const QString rtsp = vs->rtspUrl()->rawValue().toString().trimmed();
            if (!rtsp.isEmpty()) {
                const QUrl u(rtsp);
                if (!u.host().isEmpty() && u.host() != QStringLiteral("0.0.0.0")) {
                    return u.host();
                }
            }
            const QString udp = vs->udpUrl()->rawValue().toString().trimmed();
            if (!udp.isEmpty()) {
                const QString h = udp.section(':', 0, 0).trimmed();
                if (!h.isEmpty() && h != QStringLiteral("0.0.0.0")) {
                    return h;
                }
            }
        }
    }

    return QString();
}

bool SnapshotController::_resolvePeer(QHostAddress& addr, quint16& port) const
{
    const QString host = effectiveTargetHost();
    if (host.isEmpty()) {
        return false;
    }
    if (!addr.setAddress(host)) {
        const QHostInfo info = QHostInfo::fromName(host);
        for (const QHostAddress& a : info.addresses()) {
            if (a.protocol() == QAbstractSocket::IPv4Protocol) {
                addr = a;
                break;
            }
        }
    }
    if (addr.isNull()) {
        return false;
    }
    port = static_cast<quint16>(std::clamp(_targetPort, 1, 65535));
    return true;
}

void SnapshotController::_setStatus(const QString& text)
{
    if (_statusText != text) {
        _statusText = text;
        emit statusTextChanged();
    }
}

void SnapshotController::requestSnapshot()
{
    QHostAddress peerAddr;
    quint16 peerPort = 0;
    if (!_resolvePeer(peerAddr, peerPort)) {
        _setStatus(tr("No VGM host configured"));
        return;
    }

    _activeSnapReqId = _nextReqId++;
    _activeSnapQuality = _effectiveJpegQuality();
    _snapRx.reset();
    _snapRx.reqId = _activeSnapReqId;
    _snapRx.kind = 0;
    _snapRx.active = true;

    _receiving = true;
    _selecting = false;
    _progress = 0.0;
    _snapshotAgeSec = 0.0;
    _reqRetriesLeft = 5;
    _snapTransferTimer.restart();
    _snapshotAgeTimer.restart();
    _selectRetryTimer.stop();
    emit stateChanged();
    emit progressChanged();
    emit snapshotAgeChanged();
    _setStatus(tr("Requesting snapshot (Q%1) from %2:%3...")
                   .arg(_activeSnapQuality)
                   .arg(peerAddr.toString())
                   .arg(peerPort));

    _sendSnapReq();
    _reqRetryTimer.start();
    _nackTimer.start();
}

void SnapshotController::cancelSnapshot()
{
    _reqRetryTimer.stop();
    _nackTimer.stop();
    _selectRetryTimer.stop();
    _ageTimer.stop();
    _snapRx.reset();

    const bool changed = _frozen || _receiving || _selecting;
    _frozen = false;
    _receiving = false;
    _selecting = false;
    _progress = 0.0;
    _snapshotAgeSec = 0.0;
    if (changed) {
        emit stateChanged();
    }
    emit progressChanged();
    emit snapshotAgeChanged();
    _setStatus(QString());
}

void SnapshotController::dismissConfirm()
{
    _confirmHideTimer.stop();
    if (_confirmVisible) {
        _confirmVisible = false;
        emit confirmChanged();
    }
}

void SnapshotController::selectNormalizedRect(qreal nx, qreal ny, qreal nw, qreal nh)
{
    if (!_frozen || _snapshotFrameTsNs == 0) {
        return;
    }
    nx = std::clamp<qreal>(nx, 0.0, 0.99);
    ny = std::clamp<qreal>(ny, 0.0, 0.99);
    nw = std::clamp<qreal>(nw, 0.01, 1.0 - nx);
    nh = std::clamp<qreal>(nh, 0.01, 1.0 - ny);

    _selectReqId = _nextReqId++;
    _selectFrameTsNs = _snapshotFrameTsNs;
    _selectNx = static_cast<float>(nx);
    _selectNy = static_cast<float>(ny);
    _selectNw = static_cast<float>(nw);
    _selectNh = static_cast<float>(nh);
    _selectRetriesLeft = 6;

    _confirmRx.reset();
    _confirmRx.reqId = _selectReqId;
    _confirmRx.kind = 1;
    _confirmRx.active = true;

    _selecting = true;
    _selectRttTimer.restart();
    const qint64 ageAtSelectMs = _snapshotAgeTimer.isValid() ? _snapshotAgeTimer.elapsed() : 0;
    _saveSelectionRecord(nx, ny, nw, nh, ageAtSelectMs);
    emit stateChanged();
    _setStatus(tr("Sending target selection & catching up..."));

    _sendSelectPacket();
    _selectRetryTimer.start();
    _nackTimer.start();
}

void SnapshotController::_sendSnapReq()
{
    QHostAddress addr;
    quint16 port = 0;
    if (!_resolvePeer(addr, port)) {
        return;
    }
    QByteArray pkt(12, '\0');
    std::memcpy(pkt.data(), kMagic, 4);
    pkt[4] = static_cast<char>(kMsgReq);
    pkt[5] = static_cast<char>(std::clamp(_activeSnapQuality, 10, 95));
    putLe<quint16>(pkt.data() + 6, 0);  // native width
    putLe<quint32>(pkt.data() + 8, _activeSnapReqId);
    _socket->writeDatagram(pkt, addr, port);
}

void SnapshotController::_sendNack(const RxTransfer& rx)
{
    if (!rx.active || rx.totalChunks == 0) {
        return;
    }
    QHostAddress addr;
    quint16 port = 0;
    if (!_resolvePeer(addr, port)) {
        return;
    }

    QVector<quint16> missing;
    missing.reserve(std::min<int>(rx.totalChunks - rx.receivedCount, kMaxNackIndices));
    for (quint16 i = 0; i < rx.totalChunks && missing.size() < kMaxNackIndices; ++i) {
        if (!rx.received[i]) {
            missing.push_back(i);
        }
    }
    if (missing.isEmpty()) {
        return;
    }

    QByteArray pkt(static_cast<qsizetype>(12 + missing.size() * 2), '\0');
    std::memcpy(pkt.data(), kMagic, 4);
    pkt[4] = static_cast<char>(kMsgNack);
    pkt[5] = static_cast<char>(rx.kind);
    putLe<quint16>(pkt.data() + 6, static_cast<quint16>(missing.size()));
    putLe<quint32>(pkt.data() + 8, rx.reqId);
    for (qsizetype i = 0; i < missing.size(); ++i) {
        putLe<quint16>(pkt.data() + 12 + i * 2, missing[i]);
    }
    _socket->writeDatagram(pkt, addr, port);
}

void SnapshotController::_sendAck(quint32 reqId, quint8 kind)
{
    QHostAddress addr;
    quint16 port = 0;
    if (!_resolvePeer(addr, port)) {
        return;
    }
    QByteArray pkt(12, '\0');
    std::memcpy(pkt.data(), kMagic, 4);
    pkt[4] = static_cast<char>(kMsgAck);
    pkt[5] = static_cast<char>(kind);
    putLe<quint16>(pkt.data() + 6, 0);
    putLe<quint32>(pkt.data() + 8, reqId);
    // Send twice for packet-loss resilience
    _socket->writeDatagram(pkt, addr, port);
    _socket->writeDatagram(pkt, addr, port);
}

void SnapshotController::_sendSelectPacket()
{
    QHostAddress addr;
    quint16 port = 0;
    if (!_resolvePeer(addr, port)) {
        return;
    }
    QByteArray pkt(36, '\0');
    std::memcpy(pkt.data(), kMagic, 4);
    pkt[4] = static_cast<char>(kMsgSelect);
    pkt[5] = 0;
    putLe<quint16>(pkt.data() + 6, 0);
    putLe<quint32>(pkt.data() + 8, _selectReqId);
    putLe<quint64>(pkt.data() + 12, _selectFrameTsNs);
    putLe<float>(pkt.data() + 20, _selectNx);
    putLe<float>(pkt.data() + 24, _selectNy);
    putLe<float>(pkt.data() + 28, _selectNw);
    putLe<float>(pkt.data() + 32, _selectNh);
    _socket->writeDatagram(pkt, addr, port);
}

void SnapshotController::_onReadyRead()
{
    while (_socket->hasPendingDatagrams()) {
        QByteArray dgram;
        dgram.resize(static_cast<int>(_socket->pendingDatagramSize()));
        _socket->readDatagram(dgram.data(), dgram.size());
        if (dgram.size() < 5 || std::memcmp(dgram.constData(), kMagic, 4) != 0) {
            continue;
        }
        const quint8 msgType = static_cast<quint8>(dgram[4]);
        if (msgType == kMsgChunk) {
            _handleChunk(dgram);
        } else if (msgType == kMsgSelAck && dgram.size() >= 12) {
            const quint32 reqId = getLe<quint32>(dgram.constData() + 8);
            if (reqId == _selectReqId) {
                _selectRetryTimer.stop();
                _frozen = false;
                _ageTimer.stop();
                emit stateChanged();
                _setStatus(tr("Target received — tracker catching up to live frame..."));
            }
        }
    }
}

void SnapshotController::_handleChunk(const QByteArray& dgram)
{
    if (dgram.size() < kChunkHdrSize) {
        return;
    }
    const char* p = dgram.constData();
    const quint8 kind = static_cast<quint8>(p[5]);
    const quint16 totalChunks = getLe<quint16>(p + 6);
    const quint16 chunkIdx = getLe<quint16>(p + 8);
    const quint16 metaU16 = getLe<quint16>(p + 10);
    const quint32 reqId = getLe<quint32>(p + 12);
    const quint64 frameTsNs = getLe<quint64>(p + 16);
    const quint16 imgW = getLe<quint16>(p + 24);
    const quint16 imgH = getLe<quint16>(p + 26);
    const quint32 totalBytes = getLe<quint32>(p + 28);
    const quint32 metaU32 = getLe<quint32>(p + 32);

    if (totalChunks == 0 || chunkIdx >= totalChunks) {
        return;
    }

    RxTransfer& rx = (kind == 1) ? _confirmRx : _snapRx;
    if (!rx.active || rx.reqId != reqId) {
        return;
    }

    if (rx.totalChunks == 0) {
        rx.totalChunks = totalChunks;
        rx.frameTsNs = frameTsNs;
        rx.imgW = imgW;
        rx.imgH = imgH;
        rx.totalBytes = totalBytes;
        rx.metaU32 = metaU32;
        rx.metaU16 = metaU16;
        rx.chunks.resize(totalChunks);
        rx.received.fill(false, totalChunks);
        if (kind == 0) {
            _reqRetryTimer.stop();
        }
    }

    if (!rx.received[chunkIdx]) {
        rx.chunks[chunkIdx] = dgram.mid(kChunkHdrSize);
        rx.received[chunkIdx] = true;
        rx.receivedCount++;
    }

    if (kind == 0) {
        _progress = static_cast<qreal>(rx.receivedCount) / static_cast<qreal>(rx.totalChunks);
        emit progressChanged();
        const double elapsedSec = static_cast<double>(_snapshotAgeTimer.elapsed()) / 1000.0;
        _setStatus(tr("Receiving snapshot %1/%2 (%3% · %4s)")
                       .arg(rx.receivedCount)
                       .arg(rx.totalChunks)
                       .arg(qRound(_progress * 100.0))
                       .arg(elapsedSec, 0, 'f', 1));
    }

    if (rx.receivedCount == rx.totalChunks) {
        _finishTransfer(rx);
    }
}

void SnapshotController::_finishTransfer(RxTransfer& rx)
{
    QByteArray jpeg;
    jpeg.reserve(static_cast<int>(rx.totalBytes));
    for (const QByteArray& c : rx.chunks) {
        jpeg.append(c);
    }
    _sendAck(rx.reqId, rx.kind);

    QImage decoded;
    decoded.loadFromData(jpeg, "JPEG");

    const quint8 kind = rx.kind;
    const quint64 tsNs = rx.frameTsNs;
    const quint32 metaU32 = rx.metaU32;
    const quint16 metaU16 = rx.metaU16;
    const int totalChunks = rx.totalChunks;
    const int nackRounds = rx.nackRounds;
    const int jpegKb = std::max(1, static_cast<int>((jpeg.size() + 512) / 1024));
    rx.reset();

    if (!_snapRx.active && !_confirmRx.active) {
        _nackTimer.stop();
    }

    if (decoded.isNull()) {
        qCWarning(FoxFourSnapshotLog) << "Failed to decode JPEG for kind=" << kind;
        if (kind == 0) {
            _receiving = false;
            emit stateChanged();
            _setStatus(tr("Snapshot decode failed"));
        }
        return;
    }

    if (kind == 0) {
        {
            QMutexLocker lock(&_imageStore->mutex);
            _imageStore->snapshotImage = decoded;
        }
        _snapshotWidth = decoded.width();
        _snapshotHeight = decoded.height();
        _snapshotSizeKb = jpegKb;
        _snapshotQuality = _activeSnapQuality;
        _snapshotFrameTsNs = tsNs;
        _snapshotSeq++;
        _receiving = false;
        _frozen = true;
        _progress = 1.0;
        _snapshotAgeSec = static_cast<double>(_snapshotAgeTimer.elapsed()) / 1000.0;
        _ageTimer.start();

        const qint64 rxMs = _snapTransferTimer.elapsed();
        _saveSnapshotRecord(jpeg, totalChunks, nackRounds, rxMs);
        qCInfo(FoxFourSnapshotLog) << "Snapshot received:" << _snapshotWidth << "x" << _snapshotHeight
                                   << jpegKb << "KB (Q=" << _snapshotQuality << ") in" << rxMs << "ms";

        emit snapshotChanged();
        emit progressChanged();
        emit stateChanged();
        emit snapshotAgeChanged();
        _setStatus(tr("FROZEN (%1 KB · Q%2 · %3 ms) · Click target · Esc to cancel")
                       .arg(jpegKb)
                       .arg(_snapshotQuality)
                       .arg(rxMs));
    } else {
        {
            QMutexLocker lock(&_imageStore->mutex);
            _imageStore->confirmImage = decoded;
        }
        const bool lockOk = (metaU32 & 0x80000000U) != 0;
        const quint32 catchupMs = (metaU32 & 0x7FFFFFFFU);
        _confirmSeq++;
        _confirmLocked = lockOk;
        _confirmVisible = true;
        _confirmText = lockOk
                           ? tr("LOCKED · %1 ms catch-up (%2 steps)").arg(catchupMs).arg(metaU16)
                           : tr("LOCK LOST · %1 ms (%2 steps)").arg(catchupMs).arg(metaU16);
        _selecting = false;
        _frozen = false;
        _selectRetryTimer.stop();
        _ageTimer.stop();
        _confirmHideTimer.start();

        const qint64 selectRttMs = _selectRttTimer.isValid() ? _selectRttTimer.elapsed() : 0;
        const qint64 totalE2eMs = _snapshotAgeTimer.isValid() ? _snapshotAgeTimer.elapsed() : 0;
        _saveConfirmRecord(jpeg, lockOk, catchupMs, metaU16, selectRttMs, totalE2eMs);

        if (lockOk) {
            if (auto* mvm = MultiVehicleManager::instance()) {
                if (Vehicle* v = mvm->activeVehicle()) {
                    if (auto* cm = v->cameraManager()) {
                        if (auto* cam = cm->currentCameraInstance()) {
                            cam->setTrackingEnabled(true);
                        }
                    }
                }
            }
        }

        emit stateChanged();
        emit confirmChanged();
        _setStatus(QString());
    }
}

void SnapshotController::_onReqRetryTimeout()
{
    if (!_snapRx.active || _snapRx.totalChunks > 0) {
        _reqRetryTimer.stop();
        return;
    }
    if (_reqRetriesLeft-- > 0) {
        _sendSnapReq();
        return;
    }
    _reqRetryTimer.stop();
    _nackTimer.stop();
    _snapRx.reset();
    _receiving = false;
    emit stateChanged();
    _setStatus(tr("Snapshot timeout — check VGM link (:5601)"));
}

void SnapshotController::_onNackTimeout()
{
    auto tickRx = [this](RxTransfer& rx, bool isSnap) {
        if (!rx.active || rx.totalChunks == 0) {
            return;
        }
        if (++rx.nackRounds > 35) {
            rx.reset();
            if (isSnap) {
                _receiving = false;
                emit stateChanged();
                _setStatus(tr("Snapshot incomplete — link lost"));
            } else {
                _selecting = false;
                emit stateChanged();
                _setStatus(QString());
            }
            return;
        }
        _sendNack(rx);
    };

    tickRx(_snapRx, true);
    tickRx(_confirmRx, false);

    if (!_snapRx.active && !_confirmRx.active) {
        _nackTimer.stop();
    }
}

void SnapshotController::_onSelectRetryTimeout()
{
    if (!_selecting) {
        _selectRetryTimer.stop();
        return;
    }
    if (_selectRetriesLeft-- > 0) {
        _sendSelectPacket();
        return;
    }
    _selectRetryTimer.stop();
    _selecting = false;
    _frozen = false;
    _ageTimer.stop();
    emit stateChanged();
    _setStatus(tr("Target select timeout — VGM did not ACK"));
}

void SnapshotController::_onAgeTimeout()
{
    if (!_frozen) {
        _ageTimer.stop();
        return;
    }
    _snapshotAgeSec = static_cast<double>(_snapshotAgeTimer.elapsed()) / 1000.0;
    emit snapshotAgeChanged();
}

void SnapshotController::_onConfirmHideTimeout()
{
    dismissConfirm();
}

QString SnapshotController::_snapshotSaveDir() const
{
    QString baseDir;
    if (auto* sm = SettingsManager::instance()) {
        if (auto* as = sm->appSettings()) {
            baseDir = as->savePath()->rawValue().toString().trimmed();
        }
    }
    if (baseDir.isEmpty()) {
        baseDir = QDir(QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation))
                      .filePath(QStringLiteral("QGroundControl"));
    }
    const QString snapDir = QDir(baseDir).filePath(QStringLiteral("Snapshots"));
    QDir().mkpath(snapDir);
    return snapDir;
}

void SnapshotController::_writeActiveRecordJson() const
{
    if (_activeRecordStem.isEmpty() || _activeRecordJson.isEmpty()) {
        return;
    }
    const QString jsonPath = QDir(_snapshotSaveDir()).filePath(_activeRecordStem + QStringLiteral(".json"));
    QFile f(jsonPath);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(_activeRecordJson).toJson(QJsonDocument::Indented));
    }
}

void SnapshotController::_saveSnapshotRecord(const QByteArray& rawJpeg, int totalChunks, int nackRounds, qint64 rxMs)
{
    const QDateTime nowUtc = QDateTime::currentDateTimeUtc();
    const QString tsStamp = nowUtc.toLocalTime().toString(QStringLiteral("yyyy-MM-dd_HH-mm-ss"));
    _activeRecordStem = QStringLiteral("%1_req%2").arg(tsStamp).arg(_activeSnapReqId);

    const QString dir = _snapshotSaveDir();
    const QString imgName = _activeRecordStem + QStringLiteral(".jpg");
    QFile imgFile(QDir(dir).filePath(imgName));
    if (imgFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        imgFile.write(rawJpeg);
    }

    _activeRecordJson = QJsonObject{
        {QStringLiteral("timestamp_utc"), nowUtc.toString(Qt::ISODateWithMs)},
        {QStringLiteral("req_id"), static_cast<qint64>(_activeSnapReqId)},
        {QStringLiteral("frame_ts_ns"), QString::number(_snapshotFrameTsNs)},
        {QStringLiteral("image_file"), imgName},
        {QStringLiteral("width"), _snapshotWidth},
        {QStringLiteral("height"), _snapshotHeight},
        {QStringLiteral("jpeg_bytes"), static_cast<qint64>(rawJpeg.size())},
        {QStringLiteral("jpeg_quality"), _snapshotQuality},
        {QStringLiteral("total_chunks"), totalChunks},
        {QStringLiteral("nack_rounds"), nackRounds},
        {QStringLiteral("transfer_ms"), rxMs},
    };
    _writeActiveRecordJson();
    qCInfo(FoxFourSnapshotLog) << "Saved snapshot to" << QDir(dir).filePath(imgName);
}

void SnapshotController::_saveSelectionRecord(qreal nx, qreal ny, qreal nw, qreal nh, qint64 ageAtSelectMs)
{
    if (_activeRecordStem.isEmpty()) {
        return;
    }
    const int xPx = qRound(nx * _snapshotWidth);
    const int yPx = qRound(ny * _snapshotHeight);
    const int wPx = qRound(nw * _snapshotWidth);
    const int hPx = qRound(nh * _snapshotHeight);

    QString annotatedName;
    if (_imageStore) {
        QImage annotated;
        {
            QMutexLocker lock(&_imageStore->mutex);
            annotated = _imageStore->snapshotImage.copy();
        }
        if (!annotated.isNull()) {
            QPainter painter(&annotated);
            painter.setPen(QPen(QColor(0x0b, 0xfc, 0x03), std::max(2, annotated.width() / 480)));
            painter.drawRect(QRect(xPx, yPx, wPx, hPx));
            painter.end();
            annotatedName = _activeRecordStem + QStringLiteral("_selected.jpg");
            annotated.save(QDir(_snapshotSaveDir()).filePath(annotatedName), "JPEG", 90);
        }
    }

    QJsonObject selObj{
        {QStringLiteral("nx"), nx},
        {QStringLiteral("ny"), ny},
        {QStringLiteral("nw"), nw},
        {QStringLiteral("nh"), nh},
        {QStringLiteral("x_px"), xPx},
        {QStringLiteral("y_px"), yPx},
        {QStringLiteral("w_px"), wPx},
        {QStringLiteral("h_px"), hPx},
        {QStringLiteral("age_at_select_ms"), ageAtSelectMs},
    };
    if (!annotatedName.isEmpty()) {
        selObj.insert(QStringLiteral("annotated_image_file"), annotatedName);
    }
    _activeRecordJson.insert(QStringLiteral("selection"), selObj);
    _writeActiveRecordJson();
}

void SnapshotController::_saveConfirmRecord(const QByteArray& rawJpeg, bool lockOk, quint32 catchupMs,
                                            quint16 catchupSteps, qint64 selectRttMs, qint64 totalE2eMs)
{
    if (_activeRecordStem.isEmpty()) {
        return;
    }
    const QString confirmName = _activeRecordStem + QStringLiteral("_confirm.jpg");
    QFile f(QDir(_snapshotSaveDir()).filePath(confirmName));
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(rawJpeg);
    }

    _activeRecordJson.insert(QStringLiteral("confirm"),
                             QJsonObject{
                                 {QStringLiteral("image_file"), confirmName},
                                 {QStringLiteral("locked"), lockOk},
                                 {QStringLiteral("catchup_ms"), static_cast<qint64>(catchupMs)},
                                 {QStringLiteral("catchup_steps"), static_cast<int>(catchupSteps)},
                                 {QStringLiteral("select_rtt_ms"), selectRttMs},
                                 {QStringLiteral("total_e2e_ms"), totalE2eMs},
                             });
    _writeActiveRecordJson();
}
