# วิธีตรวจสอบ Active Directory Windows Server 2019 ว่ายัง Sync กันอยู่ทั้ง 2 ตัว

ถ้ามี Domain Controller 2 ตัวบน **Windows Server 2019** สามารถตรวจสอบว่า Active Directory ยัง Replicate หรือ Sync กันปกติได้ตามขั้นตอนนี้ ควรรันคำสั่งจากเครื่อง DC ตัวใดตัวหนึ่งด้วย **Command Prompt หรือ PowerShell แบบ Run as administrator**

## 1. ตรวจสอบภาพรวม Replication

```cmd
repadmin /replsummary
```

ตัวอย่างผลลัพธ์ปกติ:

```text
Source DSA          largest delta    fails/total %%   error
DC01                00h:03m:20s       0 / 10     0
DC02                00h:02m:45s       0 / 10     0
```

ค่าที่ควรตรวจสอบ:

- `fails/total` ต้องเป็น `0`
- `%` ต้องเป็น `0`
- `largest delta` ควรใกล้เคียงกับรอบ Replication ของระบบ
- ต้องไม่มี Error เช่น `1722`, `1256`, `8453` หรือ `58`

หากเห็นลักษณะนี้ แสดงว่ามีปัญหา:

```text
DC02     >60 days     5 / 5    100    (1722) The RPC server is unavailable
```

---

## 2. ตรวจสอบรายละเอียด Replication ของ DC แต่ละตัว

```cmd
repadmin /showrepl
```

หรือระบุชื่อ DC โดยตรง:

```cmd
repadmin /showrepl DC01
repadmin /showrepl DC02
```

ให้ดูข้อความ:

```text
Last attempt ... was successful.
```

และ:

```text
0 consecutive failure(s)
```

ถ้าต้องการตรวจทุก DC ใน Forest:

```cmd
repadmin /showrepl * /csv > C:\Temp\AD-Replication.csv
```

สามารถเปิดไฟล์ CSV ด้วย Excel เพื่อกรองรายการที่มี Error ได้

---

## 3. ตรวจสอบสถานะ DC ด้วย DCDIAG

ตรวจสอบ DC ตัวที่กำลังล็อกอินอยู่:

```cmd
dcdiag /v
```

ตรวจทุก DC:

```cmd
dcdiag /e /v
```

ตรวจเฉพาะส่วนที่สำคัญ:

```cmd
dcdiag /test:Replications
dcdiag /test:DNS
dcdiag /test:Services
dcdiag /test:Advertising
dcdiag /test:SysVolCheck
dcdiag /test:NetLogons
```

หรือบันทึกผลลงไฟล์:

```cmd
dcdiag /e /v /c > C:\Temp\DCDIAG-Full.txt
```

ผลปกติควรแสดง:

```text
passed test Replications
passed test DNS
passed test Advertising
passed test SysVolCheck
passed test NetLogons
```

ถ้าพบ `failed test` ต้องตรวจสอบหัวข้อนั้นเพิ่มเติม

---

## 4. ทดสอบสร้าง Object เพื่อยืนยันการ Sync จริง

วิธีที่ชัดเจนที่สุดคือสร้างข้อมูลทดสอบบน DC01 แล้วตรวจสอบจาก DC02

### บน DC01

เปิด **Active Directory Users and Computers** แล้วสร้าง OU เช่น:

```text
AD-Replication-Test
```

หรือใช้ PowerShell:

```powershell
New-ADOrganizationalUnit `
  -Name "AD-Replication-Test" `
  -Path "DC=example,DC=local"
```

### บน DC02

เปิด Active Directory Users and Computers แล้วเลือก:

```text
Change Domain Controller
```

เปลี่ยนไปเชื่อมต่อ `DC02` จากนั้นกด Refresh และตรวจสอบว่า OU ปรากฏหรือไม่

หรือใช้ PowerShell ระบุ DC02:

```powershell
Get-ADOrganizationalUnit `
  -Identity "OU=AD-Replication-Test,DC=example,DC=local" `
  -Server DC02
```

หากค้นพบ OU แสดงว่า Directory Replication ทำงานอยู่

หลังทดสอบเสร็จให้ลบ OU:

```powershell
Remove-ADOrganizationalUnit `
  -Identity "OU=AD-Replication-Test,DC=example,DC=local" `
  -Recursive
```

> เปลี่ยน `example.local`, `DC01` และ `DC02` ให้ตรงกับระบบจริง

---

## 5. ตรวจสอบ SYSVOL และ NETLOGON

ทั้งสอง DC ต้องแชร์โฟลเดอร์ `SYSVOL` และ `NETLOGON`

```cmd
net view \\DC01
net view \\DC02
```

ควรเห็น:

```text
NETLOGON
SYSVOL
```

ตรวจสอบสถานะ SYSVOL ด้วย:

```cmd
dcdiag /test:SysVolCheck /test:NetLogons
```

และตรวจค่า registry:

```cmd
reg query HKLM\SYSTEM\CurrentControlSet\Services\Netlogon\Parameters /v SysVolReady
```

ค่าปกติ:

```text
SysVolReady    REG_DWORD    0x1
```

---

## 6. ตรวจสอบ DFS Replication ของ SYSVOL

Windows Server 2019 ใช้ **DFSR** สำหรับ Replication ของ SYSVOL

ตรวจสอบสถานะ DFSR:

```cmd
dfsrdiag ReplicationState
```

ตรวจ Backlog จาก DC01 ไป DC02:

```cmd
dfsrdiag backlog /rgname:"Domain System Volume" /rfname:"SYSVOL Share" /smem:DC01 /rmem:DC02
```

ตรวจย้อนกลับจาก DC02 ไป DC01:

```cmd
dfsrdiag backlog /rgname:"Domain System Volume" /rfname:"SYSVOL Share" /smem:DC02 /rmem:DC01
```

ถ้าไม่มี Backlog หรือมีเพียงเล็กน้อยและลดลงเรื่อย ๆ ถือว่าปกติ

สามารถตรวจ Event Viewer ที่:

```text
Applications and Services Logs
└─ DFS Replication
```

Event ที่ควรระวัง:

- `2213` การ Replication ถูกหยุดหลังจาก Dirty Shutdown
- `4012` DC ขาดการติดต่อเกิน MaxOfflineTimeInDays
- `4614` กำลังรอ Initial Replication
- `4602` SYSVOL Initial Sync สำเร็จ

---

## 7. ตรวจสอบ DNS

Active Directory พึ่งพา DNS โดยตรง ถ้า DNS ผิด Replication มักมีปัญหา

```cmd
dcdiag /test:dns /e /v
```

ตรวจการค้นหาชื่อ DC:

```cmd
nslookup DC01.example.local
nslookup DC02.example.local
```

ตรวจ Service Location Records:

```cmd
nslookup -type=SRV _ldap._tcp.dc._msdcs.example.local
nslookup -type=SRV _kerberos._tcp.example.local
```

ผลลัพธ์ควรพบทั้ง DC01 และ DC02 ตามการตั้งค่า Site และ DNS

### แนวทางตั้ง DNS Adapter

ตัวอย่าง:

**DC01**

```text
Preferred DNS: IP ของ DC02
Alternate DNS: IP ของ DC01 หรือ 127.0.0.1
```

**DC02**

```text
Preferred DNS: IP ของ DC01
Alternate DNS: IP ของ DC02 หรือ 127.0.0.1
```

ไม่ควรกำหนด Public DNS เช่น `8.8.8.8` หรือ `1.1.1.1` โดยตรงใน Network Adapter ของ Domain Controller ให้ตั้ง External Forwarder ใน DNS Server แทน

---

## 8. ตรวจสอบเวลา

เวลาแตกต่างกันมากเกินไปจะกระทบ Kerberos และ Replication โดยค่าเริ่มต้น Kerberos ยอมให้คลาดเคลื่อนได้ประมาณ 5 นาที

```cmd
w32tm /query /status
w32tm /query /source
w32tm /monitor
```

ตรวจสอบ DC ที่ถือ PDC Emulator:

```cmd
netdom query fsmo
```

เครื่องที่ถือ `PDC Emulator` ควร Sync เวลากับแหล่ง NTP ภายนอกที่เชื่อถือได้ ส่วน DC และเครื่องสมาชิกอื่นควร Sync ตาม Domain Hierarchy

---

## 9. บังคับ Replication เพื่อทดสอบ

ตรวจสถานะก่อน:

```cmd
repadmin /replsummary
```

จากนั้นสั่ง Sync ทุก Naming Context:

```cmd
repadmin /syncall /AdeP
```

ความหมาย:

- `/A` Sync ทุก Naming Context
- `/d` แสดง Distinguished Name
- `/e` รวม DC ในทุก Site
- `/P` ดันการเปลี่ยนแปลงออกไปยัง Replication Partner

หลังรันให้ตรวจอีกครั้ง:

```cmd
repadmin /replsummary
repadmin /showrepl
```

> การบังคับ Sync ไม่ใช่การแก้สาเหตุ หากมี DNS, RPC, Firewall, Time Sync หรือ Secure Channel ผิดปกติ Error จะกลับมาอีก

---

## ชุดคำสั่งตรวจสอบแบบรวดเร็ว

รันตามลำดับนี้ได้เลย:

```cmd
netdom query fsmo
repadmin /replsummary
repadmin /showrepl
dcdiag /test:Replications
dcdiag /test:DNS
dcdiag /test:Advertising
dcdiag /test:SysVolCheck
dcdiag /test:NetLogons
w32tm /monitor
dfsrdiag ReplicationState
```

## เกณฑ์สรุปว่า Sync ปกติ

ถือว่า DC ทั้งสองยัง Sync กันปกติเมื่อ:

- `repadmin /replsummary` แสดง Failure เป็น `0`
- `repadmin /showrepl` แสดง `Last attempt was successful`
- `dcdiag` ผ่าน `Replications`, `DNS`, `Advertising`, `SysVolCheck` และ `NetLogons`
- DC ทั้งสองแชร์ `SYSVOL` และ `NETLOGON`
- ไม่มี DFSR Backlog ค้างจำนวนมาก
- สร้าง OU หรือ User ที่ DC01 แล้วตรวจพบจาก DC02
- เวลา DC ทั้งสองไม่คลาดเคลื่อนผิดปกติ
- Event Viewer ไม่มี AD DS, DNS Server หรือ DFS Replication Error ต่อเนื่อง

คำสั่งสำคัญที่สุดสำหรับตรวจเบื้องต้นคือ:

```cmd
repadmin /replsummary
```

ถ้าค่า `fails/total` ของ DC ทั้งสองเป็น `0` ถือว่า Replication ระดับ Directory ปกติในเบื้องต้น แต่ควรตรวจ `DCDIAG`, `SYSVOL` และ `DFSR` ร่วมด้วยเพื่อยืนยันครบทุกส่วนครับ
