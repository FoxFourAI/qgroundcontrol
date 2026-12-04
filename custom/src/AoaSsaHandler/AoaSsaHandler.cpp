#include "AoaSsaHandler.h"

#include "Vehicle.h"

AoaSsaHandler::AoaSsaHandler(Vehicle* vehicle, QObject* parent) : QObject(parent)
{
    connect(vehicle, &Vehicle::mavlinkMessageReceived, this, &AoaSsaHandler::handleMavMsg);
}

double AoaSsaHandler::aoa() const
{
    return _aoa;
}

double AoaSsaHandler::ssa() const
{
    return _ssa;
}

void AoaSsaHandler::handleMavMsg(const mavlink_message_t& msg) {
    if(msg.msgid != MAVLINK_MSG_ID_AOA_SSA) {
        return;
    }
    mavlink_aoa_ssa_t decoded;
    mavlink_msg_aoa_ssa_decode(&msg, &decoded);

    _aoa = decoded.AOA;
    _ssa = decoded.SSA;
    emit infoReceived();
}
