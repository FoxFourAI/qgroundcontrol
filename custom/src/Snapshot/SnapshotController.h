#pragma once

#include <QtCore/QByteArray>
#include <QtCore/QElapsedTimer>
#include <QtCore/QJsonObject>
#include <QtCore/QMutex>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QTimer>
#include <QtCore/QVector>
#include <QtGui/QImage>
#include <QtNetwork/QHostAddress>
#include <QtNetwork/QUdpSocket>
#include <QtQuick/QQuickImageProvider>

#include <memory>

struct SnapshotImageStore
{
    QMutex mutex;
    QImage snapshotImage;
    QImage confirmImage;
};

class SnapshotImageProvider : public QQuickImageProvider
{
public:
    explicit SnapshotImageProvider(std::shared_ptr<SnapshotImageStore> store);
    QImage requestImage(const QString& id, QSize* size, const QSize& requestedSize) override;

private:
    std::shared_ptr<SnapshotImageStore> _store;
};

class SnapshotController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool frozen READ frozen NOTIFY stateChanged)
    Q_PROPERTY(bool receiving READ receiving NOTIFY stateChanged)
    Q_PROPERTY(bool selecting READ selecting NOTIFY stateChanged)
    Q_PROPERTY(qreal progress READ progress NOTIFY progressChanged)
    Q_PROPERTY(int snapshotSeq READ snapshotSeq NOTIFY snapshotChanged)
    Q_PROPERTY(int snapshotWidth READ snapshotWidth NOTIFY snapshotChanged)
    Q_PROPERTY(int snapshotHeight READ snapshotHeight NOTIFY snapshotChanged)
    Q_PROPERTY(int snapshotSizeKb READ snapshotSizeKb NOTIFY snapshotChanged)
    Q_PROPERTY(int snapshotQuality READ snapshotQuality NOTIFY snapshotChanged)
    Q_PROPERTY(double snapshotAgeSec READ snapshotAgeSec NOTIFY snapshotAgeChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY statusTextChanged)
    Q_PROPERTY(int confirmSeq READ confirmSeq NOTIFY confirmChanged)
    Q_PROPERTY(bool confirmVisible READ confirmVisible NOTIFY confirmChanged)
    Q_PROPERTY(bool confirmLocked READ confirmLocked NOTIFY confirmChanged)
    Q_PROPERTY(QString confirmText READ confirmText NOTIFY confirmChanged)
    Q_PROPERTY(QString targetHost READ targetHost WRITE setTargetHost NOTIFY targetChanged)
    Q_PROPERTY(QString effectiveTargetHost READ effectiveTargetHost NOTIFY targetChanged)
    Q_PROPERTY(int targetPort READ targetPort WRITE setTargetPort NOTIFY targetChanged)
    Q_PROPERTY(int jpegQuality READ jpegQuality WRITE setJpegQuality NOTIFY targetChanged)

public:
    explicit SnapshotController(QObject* parent = nullptr);
    ~SnapshotController() override = default;

    std::shared_ptr<SnapshotImageStore> imageStore() const { return _imageStore; }

    bool frozen() const { return _frozen; }
    bool receiving() const { return _receiving; }
    bool selecting() const { return _selecting; }
    qreal progress() const { return _progress; }
    int snapshotSeq() const { return _snapshotSeq; }
    int snapshotWidth() const { return _snapshotWidth; }
    int snapshotHeight() const { return _snapshotHeight; }
    int snapshotSizeKb() const { return _snapshotSizeKb; }
    int snapshotQuality() const { return _snapshotQuality; }
    double snapshotAgeSec() const { return _snapshotAgeSec; }
    QString statusText() const { return _statusText; }
    int confirmSeq() const { return _confirmSeq; }
    bool confirmVisible() const { return _confirmVisible; }
    bool confirmLocked() const { return _confirmLocked; }
    QString confirmText() const { return _confirmText; }

    QString targetHost() const { return _targetHost; }
    void setTargetHost(const QString& host);
    QString effectiveTargetHost() const;

    int targetPort() const { return _targetPort; }
    void setTargetPort(int port);

    int jpegQuality() const { return _jpegQuality; }
    void setJpegQuality(int quality);

    Q_INVOKABLE void requestSnapshot();
    Q_INVOKABLE void cancelSnapshot();
    Q_INVOKABLE void dismissConfirm();
    Q_INVOKABLE void selectNormalizedRect(qreal nx, qreal ny, qreal nw, qreal nh);

signals:
    void stateChanged();
    void progressChanged();
    void snapshotChanged();
    void snapshotAgeChanged();
    void statusTextChanged();
    void confirmChanged();
    void targetChanged();

private slots:
    void _onReadyRead();
    void _onReqRetryTimeout();
    void _onNackTimeout();
    void _onSelectRetryTimeout();
    void _onAgeTimeout();
    void _onConfirmHideTimeout();

private:
    struct RxTransfer
    {
        quint32 reqId = 0;
        quint8 kind = 0;
        quint64 frameTsNs = 0;
        quint16 imgW = 0;
        quint16 imgH = 0;
        quint32 totalBytes = 0;
        quint32 metaU32 = 0;
        quint16 metaU16 = 0;
        quint16 totalChunks = 0;
        quint16 receivedCount = 0;
        QVector<QByteArray> chunks;
        QVector<bool> received;
        bool active = false;
        int nackRounds = 0;

        void reset()
        {
            reqId = 0;
            kind = 0;
            frameTsNs = 0;
            imgW = 0;
            imgH = 0;
            totalBytes = 0;
            metaU32 = 0;
            metaU16 = 0;
            totalChunks = 0;
            receivedCount = 0;
            chunks.clear();
            received.clear();
            active = false;
            nackRounds = 0;
        }
    };

    bool _resolvePeer(QHostAddress& addr, quint16& port) const;
    int _effectiveJpegQuality() const;
    void _sendSnapReq();
    void _sendNack(const RxTransfer& rx);
    void _sendAck(quint32 reqId, quint8 kind);
    void _sendSelectPacket();
    void _handleChunk(const QByteArray& datagram);
    void _finishTransfer(RxTransfer& rx);
    void _setStatus(const QString& text);
    QString _snapshotSaveDir() const;
    void _saveSnapshotRecord(const QByteArray& rawJpeg, int totalChunks, int nackRounds, qint64 rxMs);
    void _saveSelectionRecord(qreal nx, qreal ny, qreal nw, qreal nh, qint64 ageAtSelectMs);
    void _saveConfirmRecord(const QByteArray& rawJpeg, bool lockOk, quint32 catchupMs, quint16 catchupSteps,
                            qint64 selectRttMs, qint64 totalE2eMs);
    void _writeActiveRecordJson() const;

    std::shared_ptr<SnapshotImageStore> _imageStore;
    QUdpSocket* _socket = nullptr;

    QString _targetHost;
    int _targetPort = 5601;
    int _jpegQuality = 80;

    bool _frozen = false;
    bool _receiving = false;
    bool _selecting = false;
    qreal _progress = 0.0;
    int _snapshotSeq = 0;
    int _snapshotWidth = 0;
    int _snapshotHeight = 0;
    int _snapshotSizeKb = 0;
    int _snapshotQuality = 80;
    int _activeSnapQuality = 80;
    quint64 _snapshotFrameTsNs = 0;
    quint32 _nextReqId = 1;
    quint32 _activeSnapReqId = 0;
    double _snapshotAgeSec = 0.0;
    QElapsedTimer _snapshotAgeTimer;
    QElapsedTimer _snapTransferTimer;
    QElapsedTimer _selectRttTimer;
    QString _statusText;
    QString _activeRecordStem;
    QJsonObject _activeRecordJson;

    int _confirmSeq = 0;
    bool _confirmVisible = false;
    bool _confirmLocked = false;
    QString _confirmText;

    RxTransfer _snapRx;
    RxTransfer _confirmRx;

    // Pending SNAP_SELECT retransmit state
    quint32 _selectReqId = 0;
    quint64 _selectFrameTsNs = 0;
    float _selectNx = 0.0f;
    float _selectNy = 0.0f;
    float _selectNw = 0.0f;
    float _selectNh = 0.0f;
    int _reqRetriesLeft = 0;
    int _selectRetriesLeft = 0;

    QTimer _reqRetryTimer;
    QTimer _nackTimer;
    QTimer _selectRetryTimer;
    QTimer _ageTimer;
    QTimer _confirmHideTimer;
};
