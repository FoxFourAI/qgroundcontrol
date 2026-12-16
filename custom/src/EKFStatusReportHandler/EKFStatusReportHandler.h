#pragma once
#include <QObject>
class Vehicle;

class EKFStatusReportHandler : public QObject
{
    Q_OBJECT
    Q_PROPERTY(uint16_t flags READ flags NOTIFY statusReceived)
    Q_PROPERTY(float velocity READ velocity NOTIFY statusReceived)
    Q_PROPERTY(float posHor READ posHor NOTIFY statusReceived)
    Q_PROPERTY(float posVert READ posVert NOTIFY statusReceived)
    Q_PROPERTY(float compass READ compass NOTIFY statusReceived)
    Q_PROPERTY(float terrainAlt READ terrainAlt NOTIFY statusReceived)
    Q_PROPERTY(float airspeed READ airspeed NOTIFY statusReceived)
public:
    EKFStatusReportHandler(Vehicle* vehicle, QObject* parent = nullptr);
    [[nodiscard]] uint16_t flags() const;
    [[nodiscard]] float velocity() const;
    [[nodiscard]] float posHor() const;
    [[nodiscard]] float posVert() const;
    [[nodiscard]] float terrainAlt() const;
    [[nodiscard]] float airspeed() const;

    float compass() const;

signals:
    void statusReceived();

private:
    void _handleMavMsg(const mavlink_message_t& msg);
    uint16_t _flags;
    float _velocity;
    float _posHor;
    float _posVert;
    float _compass;
    float _terrainAlt;
    float _airspeed;
};
