# lern-windows-server
lerning windows server 2016 2019 2022

## NTP 

```powershell
w32tm /config /manualpeerlist:"time1.nimt.or.th,0x8 time2.nimt.or.th,0x8" /syncfromflags:manual /update
```
