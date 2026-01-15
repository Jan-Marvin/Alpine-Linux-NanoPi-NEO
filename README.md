# Alpine Linux Image for [NanoPi NEO](https://wiki.friendlyelec.com/wiki/index.php/NanoPi_NEO)

## Flash to SD Card
Use [Rufus](https://rufus.ie/) on Windows or:

```
dd if=alpine-netboot-nanopi.img of=/dev/sdX bs=4M status=progress
```

After flashing, obtain the IP address from your DHCP server/router and connect via SSH using root@IP-ADDRESS.

Sometimes SSH connection fails, power cycle the device, wait a few minutes, and try again.
