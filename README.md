# lern-windows-server
lerning windows server 2016 2019 2022

## NTP 

```powershell
w32tm /config /manualpeerlist:"time1.nimt.or.th,0x8 time2.nimt.or.th,0x8" /syncfromflags:manual /update
```

## SYNC NOW

```powershell
w32tm.exe /config /manualpeerlist:"time1.nimt.or.th,0x8 time2.nimt.or.th,0x8" /syncfromflags:manual /update
Restart-Service -Name W32Time
w32tm.exe /resync
```

## CHECK

```powershell
w32tm.exe /query /peers
w32tm.exe /query /status
```
