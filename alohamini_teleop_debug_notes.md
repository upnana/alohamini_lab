# AlohaMini / LeRobot 联调排障总结

面向学习笔记与面试「排障经历」口述。场景：AlohaMini 双臂移动操作平台遥操作联调（树莓派跑从臂 Host，PC 跑主臂 Teleop）。

## 1. 背景与架构

| 角色 | 机器 | 职责 |
|------|------|------|
| Follower Host | Raspberry Pi | `lekiwi_host`，控制从臂 / 底盘 |
| Leader Client | PC | `teleoperate_bi.py`，读主臂并下发动作 |
| 通信 | 局域网 | PC → Pi（如 `192.168.54.27`） |

正确 Host 入口：

```bash
python -m lerobot.robots.alohamini.lekiwi_host --robot_model alohamini2
```

（错误示例：`...alohamini_host`，模块不存在。）

---

## 2. 问题清单与根因

### 2.1 浏览器 `PR_END_OF_FILE_ERROR`

- **现象**：Firefox 无法建立安全连接；表现为“网站都打不开”。
- **根因**：系统代理指向 Clash（`127.0.0.1:7897`），所选节点 TLS 握手失败；国内站也走坏节点时全站失败。
- **验证**：直连百度成功；经代理访问百度 / 谷歌出现 TLS EOF / 超时。
- **处理**：更换可用节点后恢复。
- **收获**：代理“进程在、端口在”≠链路可用；应用层 TLS 错误常要先查本地代理。

### 2.2 Clash 是否“开了两套”

- **现象**：怀疑重复启动 Clash。
- **事实**：`clash-verge`（GUI）+ `verge-mihomo`（核心）是正常双进程，不是两套冲突实例。
- **收获**：排障要区分“多实例冲突”与“正常主从进程”。

### 2.3 Host 模块名错误

- **错误**：`python -m lerobot.robots.alohamini.alohamini_host`
- **正确**：`python -m lerobot.robots.alohamini.lekiwi_host --robot_model alohamini2`
- **收获**：先查文档 / 源码入口，避免凭命名猜测。

### 2.4 udev 与串口设备节点

- **现象**：`/dev/am_arm_follower_right` 不存在；后出现串口掉线、电机 `found: {}`。
- **根因演进**：
  1. 右臂板序列号与 udev 规则不一致（规则曾为 `5B14112015`，实际曾为 `5B61035250`）。
  2. 后续右臂 USB 芯片无稳定 `ATTRS{serial}`，按序列号永远匹配失败。
  3. 可改用 USB 拓扑路径绑定（如 `KERNELS=="1-1.4"` + `idVendor`/`idProduct`）。
- **关键区分**：Follower 接 Pi；Leader 接 PC。不要把 Host 跑在 PC 上。
- **收获**：嵌入式 USB 要用稳定标识（serial 或物理口）；serial 缺失时改用口绑定。

### 2.5 在错误机器上跑 Host

- **现象**：PC（`rxn@wenxingnan`）上跑 `lekiwi_host`，报没有 `/dev/am_arm_follower_left`。
- **根因**：从臂设备只在 Pi 上；PC 的 `ttyACM*` 是主臂。
- **收获**：分布式系统先确认“进程该跑在哪台机器”。

### 2.6 串口在、电机全无（`found: {}`）

- **现象**：`ttyACM` / symlink 存在，但 Feetech 扫描电机列表为空。
- **根因**：USB 枚举正常，舵机动力电不足或掉电（电池耗尽后尤其明显）；也可能总线插头松动。
- **对照**：此前能遥操，说明不是初始接线错误，而是运行中劣化（过流、掉线、低电）。
- **收获**：`port open` ≠ `bus alive`；要分层验证：设备节点 → 总线应答 → 电流 / 力矩。

### 2.7 过流保护反复触发

软件阈值约 **2000 mA**，连续超限约 20 次则断开。

| 次数 | 电机 | 电流约 | 含义 |
|------|------|--------|------|
| 多次 | `arm_right_gripper` | 2500–2580 mA | 右夹爪阻力大 / 顶死 |
| 一次 | `base_right_wheel` | ~2410 mA | 右轮卡住或负载过大 |

- **手感验证**：断电后右夹爪能掰动但很沉 → 机械偏紧，电机持续对抗负载 → 过流。
- **收获**：过流是保护不是随机报错；电流通道可直接指向故障关节；先机械后软件。

### 2.8 主臂 `Input voltage error`

- **现象**：PC 端 `leader.connect()` 写 `Operating_Mode` 失败，`id_=6`，Feetech 报输入电压错误。
- **根因**：右主臂供电异常（未接外电 / 电压不稳 / 接触不良）。
- **收获**：舵机状态包里的硬件错误码比上层 Python traceback 更接近根因。

---

## 3. 推荐排障顺序（可复用）

```text
1. 网络 / 代理是否干扰（直连 vs 代理对比）
2. 进程是否跑在正确主机（Pi Host / PC Teleop）
3. 设备节点是否存在（ls /dev/am_* / ttyACM*）
4. udev 标识是否匹配（serial 或 USB 路径）
5. 动力电 / 电池是否充足（USB 在但电机空）
6. 总线扫描是否能发现电机 ID
7. 电流监控定位具体关节
8. 断电手感检查机械卡滞
```

---

## 4. 关键命令备忘

```bash
# Pi: Host
ssh pi5@<PI_IP>
cd ~/lerobot_alohamini && conda activate lerobot_alohamini
ls -l /dev/am_arm_follower_* /dev/ttyACM*
python -m lerobot.robots.alohamini.lekiwi_host --robot_model alohamini2

# PC: Teleop
python examples/alohamini/teleoperate_bi.py \
  --remote_ip <PI_IP> \
  --robot_model alohamini2 \
  --leader_id am_leader_bi \
  --arm_profile am-leader-6dof

# udev / 设备身份
udevadm info -a -n /dev/ttyACM0 | grep -E 'serial|idVendor|idProduct|product'
```

按 USB 口绑定右从臂示例（serial 不可用时）：

```udev
SUBSYSTEM=="tty", KERNELS=="1-1.4", ATTRS{idVendor}=="1a86", ATTRS{idProduct}=="55d3", SYMLINK+="am_arm_follower_right"
```

注意：换 USB 物理口后 `KERNELS` 会变。

---

## 5. 面试 STAR（约 1 分钟）

**Situation**  
双机（Pi + PC）遥操作联调中，出现全网无法访问、串口丢失、电机扫描为空、以及夹爪 / 轮子过流停机。

**Task**  
在不盲目改代码的前提下，定位是网络、配置、供电还是机械问题，并恢复可遥操状态。

**Action**  
- 用直连 / 代理对比定位 Clash 坏节点；  
- 核对 Host / Teleop 部署边界与正确模块入口；  
- 用 `udevadm` 发现右臂无稳定 serial，改为按 USB 口绑定；  
- 区分“USB 枚举成功”与“动力总线存活”，通过充电与冷启动恢复；  
- 用电流日志把故障收敛到具体电机，再做断电手感验证机械阻力。

**Result**  
恢复 Host 连接与基本遥操路径；明确右夹爪机械偏紧、右轮偶发卡滞是过流主因；沉淀了一套可复用的分层排障清单。

**可强调的点**：分层排查、分布式职责边界、udev 设备稳定性、过流保护与机械耦合、用测量（电流 / 序列号 / 直连对比）代替猜测。

---

## 6. 结论

表面像“软件又崩了”，实质是 **网络代理 + USB 设备标识 + 动力电 + 机械负载** 叠加。机器人系统里，`RuntimeError` / `SerialException` 往往只是最后一跳；真正有效的是把问题归到正确层级，并用一个可复现的证据（直连成功、serial 不匹配、某电机 mA、断电手感沉）钉死根因。
