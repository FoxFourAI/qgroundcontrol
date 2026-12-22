# Heartbeat relay client

The heartbeat relay client receives RTP video from a device through a UDP heartbeat protocol. It sends the RTP to a local video player, for example QGroundControl. The protocol operates through a client-side NAT, also when the NAT changes the client ports.

# Protocol

- The device listens on a UDP port for heartbeats. The default port is 5004.
- Heartbeat, from the client to the device: the 4 bytes `00 48 42 31` (`\x00HB1`), then the client time in milliseconds as an unsigned 64-bit big-endian integer.
- Acknowledgement, from the device to the client: the 4 bytes `00 48 41 31` (`\x00HA1`), then ASCII text ` codec=<h264|h265> you=<ip>:<port>`.
- The device replies to each heartbeat with an acknowledgement. The `you` field shows the client address that the device sees.
- The device sends RTP to the source IP address and UDP port of the latest heartbeat. It sends from its heartbeat port.
- The device has one client at a time. When a heartbeat comes from a new address, the device sends RTP to the new address. It stops sending to the old address.
- When no heartbeat comes for the heartbeat timeout of the device, the device stops sending.
- The device starts to send RTP only from the next keyframe.
- The first byte of an RTP version 2 packet is in the range 0x80 to 0xBF. A first byte of 0x00 is not valid RTP. Thus the client can find the acknowledgements between the RTP packets.
- The protocol does not authenticate clients. Use it only in a protected network, for example a VPN.

## General

- The relay client `heartbeat_relay.py` operates on the ground station. It does not decode or show the video.
- The relay client uses only the Python 3 standard library. It uses Tkinter for the GUI. It operates on Windows and on Linux.
- The relay client has only a GUI. It has no command line arguments. All settings are in the GUI.

## Links

- The relay client has one or more links. A link connects to one device address. Each link has these settings:
  - The name of the link.
  - The device address, `HOST[:PORT]`. The default port is 5004.
  - The heartbeat interval. The default value is 1 second.
  - The local UDP port that receives the RTP. With the default value 0, the operating system selects the port.
  - The status period. The default value is 5 seconds. A value of 0 disables the status lines.
  - Verbose diagnostics. The default value is off.
- Each link must have a different device address. A local port that is not 0 must also be different for each link.
- The operator can add, edit and remove links. The operator can edit or remove a link only when it is stopped.
- The operator starts and stops each link separately. "Start all" and "Stop all" start and stop all links.
- More than one link can run at the same time. Each running link has its own UDP socket.
- A running link sends a heartbeat to its device at each heartbeat interval. It sends from the socket that receives the RTP.
- A stopped link sends no heartbeats. The device then stops sending to it after its heartbeat timeout.

## Output

- The relay client sends RTP to one output address. The default output is `127.0.0.1:5600`. In QGroundControl, use the UDP h.264 or UDP h.265 video source on this port.
- The "Output settings" dialog changes the output address. The operator can change it only when all links are stopped.
- The links are mutually exclusive on the output. Only the active link sends RTP to the output.
  - The other running links are on standby. They receive RTP, but they do not send it to the output.
  - The operator selects the active link with "Use for QGC". The relay client does not change the active link automatically.
  - "Clear output" removes the active link. Then no link sends to the output.
  - When the active link stops, no link sends to the output.
- The relay client does not send acknowledgements to the output.

## GUI

- The main window shows the output address and the name of the active link.
- The main window shows a table with one row for each link. Each row shows these values:
  - The link name and the device address.
  - The connection status. The values are Stopped, Starting, Waiting for device, Connected / no video, Video (with the codec), No reply, Output error, Stopping, or Error (with the error text).
  - The output role: ACTIVE, Standby, or `—` for a stopped link.

## Configuration file

- The relay client keeps the settings in `config.json`. On Windows, the file is in `%LOCALAPPDATA%\QGCVideoRelay`. On Linux, the file is in `~/QGCVideoRelay`.
- The relay client saves the file each time a setting changes.
- If the relay client cannot read the file, it shows an error and stops. It does not change the file.

## Device address

- Each link accepts acknowledgements from all addresses. It accepts RTP from its device address and from the address of the latest acknowledgement.
  - A device with more than one IP address can reply from an address that is different from the heartbeat destination. The link then writes a warning with the two addresses.
  - Through a NAT, the replies from the other address do not get to the relay client. Then use the reply address as the device address.

## Logs

- The relay client writes each log line to the console, if there is a console. It also writes each line to `relay.log` in the folder of `config.json`. The relay client keeps the log file smaller than 1 MB, and it keeps two old log files.
- Each log line shows the name of the link.
- Each link writes a log line for each of these events:
  - The link starts or stops. The line shows the device address and the local port.
  - The first acknowledgement comes. The line shows the codec and the client address that the device sees.
  - The client address that the device sees changes.
  - No RTP comes for more than 1 second, and after that RTP comes again. The line shows the duration of the gap.
  - The first RTP packet comes. The line shows the SSRC and the payload type.
  - The SSRC changes. This occurs when the pipeline on the device starts again.
  - The link cannot send to the output. The line shows the error. A second line shows when sending operates again.
- The relay client writes a log line when the operator selects the active link. The line shows the link name and the output address.
- Each link writes a status line at each status period. The status line shows these values for the period:
  - The number of RTP packets, the packet rate and the bit rate.
  - The number of lost RTP packets. The link calculates this number from the RTP sequence numbers.
  - The number of heartbeats and acknowledgements.
  - The number of ignored packets and the number of send errors, when they are not 0.
- Each link writes a warning in these conditions:
  - No acknowledgement comes for 5 seconds.
  - Acknowledgements come, but no RTP comes for 3 seconds. The device sends RTP only from the next keyframe. A long GOP on the device thus delays the start of the video.
- With verbose diagnostics, the link also writes a log line for each heartbeat, each acknowledgement, each ignored packet and each lost packet.

## Errors

- Each link continues to operate when the device or the output is not available for some time. Windows reports a closed UDP port as an error on the next receive operation. The link ignores this error.

# Known limitations

- The relay client can run two links to the same device at the same time, for example through two networks. Both links send heartbeats, but the device has one client. It sends the RTP to the link that sent the latest heartbeat. Thus the RTP changes between the two links each heartbeat interval, and the active link gets only a part of the video.
