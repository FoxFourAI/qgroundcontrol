#pragma once

#include <QObject>

class Vehicle;

class AoaSsaHandler : public QObject
{
    Q_OBJECT
    Q_PROPERTY(double aoa READ aoa NOTIFY infoReceived)
    Q_PROPERTY(double ssa READ ssa NOTIFY infoReceived)
public:
    AoaSsaHandler(Vehicle* vehicle, QObject* parent = nullptr);

    double aoa() const;
    double ssa() const;

signals:
    void infoReceived();

private:
    void handleMavMsg(const mavlink_message_t& msg);
    double _aoa;
    double _ssa;
};
