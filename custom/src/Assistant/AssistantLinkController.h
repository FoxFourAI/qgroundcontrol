#pragma once

#include <QtCore/QByteArray>
#include <QtCore/QElapsedTimer>
#include <QtCore/QJsonObject>
#include <QtCore/QObject>
#include <QtCore/QString>
#include <QtCore/QTimer>
#include <QtNetwork/QNetworkAccessManager>

class AssistantLinkController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool enabled READ enabled WRITE setEnabled NOTIFY stateChanged)
    Q_PROPERTY(QString serverUrl READ serverUrl WRITE setServerUrl NOTIFY configChanged)
    Q_PROPERTY(QString sessionId READ sessionId WRITE setSessionId NOTIFY configChanged)
    Q_PROPERTY(QString liveUrl READ liveUrl NOTIFY stateChanged)
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    Q_PROPERTY(bool confirmed READ confirmed NOTIFY stateChanged)
    Q_PROPERTY(int rxPoses READ rxPoses NOTIFY stateChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)

public:
    explicit AssistantLinkController(QObject* parent = nullptr);
    ~AssistantLinkController() override = default;

    bool enabled() const { return _enabled; }
    void setEnabled(bool on);

    QString serverUrl() const { return _serverUrl; }
    void setServerUrl(const QString& url);

    QString sessionId() const { return _sessionId; }
    void setSessionId(const QString& id);
    QString liveUrl() const { return _liveUrl; }

    // "off" | "connecting" | "connected" | "rejected" | "error"
    QString state() const { return _state; }
    bool confirmed() const { return _confirmed; }
    int rxPoses() const { return _rxPoses; }
    QString statusText() const { return _statusText; }

    Q_INVOKABLE void toggle();
    Q_INVOKABLE void openLiveUrl();
    Q_INVOKABLE void copyLiveUrl();
    Q_INVOKABLE void forwardSnapshot(const QString& filename, const QByteArray& jpegBytes, const QJsonObject& meta);

signals:
    void stateChanged();
    void configChanged();

private slots:
    void _onTick();
    void _onWatchdog();

private:
    void _pingHealth();
    void _pushActiveVehiclePose();
    void _setLinkState(const QString& newState, bool isConfirmed, const QString& text);
    QString _normalizedBaseUrl() const;

    QNetworkAccessManager _nam;
    QTimer _pushTimer;
    QTimer _watchdogTimer;
    QElapsedTimer _lastConfirmTimer;

    bool _enabled = false;
    bool _requestInFlight = false;
    bool _confirmed = false;
    int _rxPoses = 0;
    QString _serverUrl;
    QString _sessionId;
    QString _liveUrl;
    QString _state = QStringLiteral("off");
    QString _statusText = QStringLiteral("Assistant OFF");
};
