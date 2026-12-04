#include "EKFStatusReportHandler.h"
#include "Vehicle.h"
EKFStatusReportHandler::EKFStatusReportHandler(Vehicle* vehicle, QObject* parent): QObject(parent) {
    connect(vehicle, &Vehicle::mavlinkMessageReceived, this, &EKFStatusReportHandler::_handleMavMsg);
}

uint16_t EKFStatusReportHandler::flags() const
{
    return _flags;
}

float EKFStatusReportHandler::velocity() const
{
    return _velocity;
}

float EKFStatusReportHandler::posHor() const
{
    return _posHor;
}

float EKFStatusReportHandler::posVert() const
{
    return _posVert;
}

float EKFStatusReportHandler::terrainAlt() const
{
    return _terrainAlt;
}

float EKFStatusReportHandler::airspeed() const
{
    return _airspeed;
}

float EKFStatusReportHandler::compass() const
{
    return _compass;
}

void EKFStatusReportHandler::_handleMavMsg(const mavlink_message_t& msg) {

    if (msg.msgid !=MAVLINK_MSG_ID_EKF_STATUS_REPORT) {
        return;
    }

    mavlink_ekf_status_report_t decoded;

    mavlink_msg_ekf_status_report_decode(&msg, &decoded);

    _flags = decoded.flags;
    _velocity = decoded.velocity_variance;
    _posHor = decoded.pos_horiz_variance;
    _posVert = decoded.pos_vert_variance;
    _compass = decoded.compass_variance;
    _terrainAlt = decoded.terrain_alt_variance;
    _airspeed = decoded.airspeed_variance;
    emit statusReceived();

}


