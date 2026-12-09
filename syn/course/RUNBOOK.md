# Report #2 服务器操作手册（DC + PrimeTime）

本文档只讲一件事：**在你有 dc_shell 和 pt_shell 的服务器上，为了让 Report #2 完整，你需要依次执行什么。**

本地那套 yosys + OpenSTA + Nangate45 是替代品，服务器上完全不用。原因写在最后。

---

## 0. 先明确 Report #2 到底要交什么

作业原文五项，逐条对应到动作：

| # | 作业要求 | 交付物 | 用什么工具 |
|---|---|---|---|
| 1 | 写 FIR core 中 ALU 的 Verilog RTL | `fir_alu.v` | — |
| 2 | 写随机激励的 testbench 验证功能 | `tb_fir_alu_pipe.v` | 仿真器 |
| 3 | 综合出 `nl.v`，用同一个 testbench 验证门级网表 | `nl.v` + 门级仿真 log | **DC** + 仿真器 |
| 4 | PrimeTime 做时序和功耗，VCD 用于精确功耗 | 时序报告 + 功耗报告 | **PT / PT-PX** |
| 5 | 迭代到满意的 PPA，必要时更新伪码/ASM/框图 | 对比表 | 循环 1~4 |

所以真正必须的工具是三个：**DC**（综合）、**仿真器**（门级仿真，VCS 或 Questa）、**PT**（时序 + 功耗）。

注意第 3 条的门级仿真 **不是可选项**。它证明综合没有把逻辑改坏，时序报告证明不了这件事。

---

## 1. 需要传到服务器的文件

只传这些，别把整个工程搬上去。

```
fir_alu.v                   ALU RTL（两级流水，基线）
fir_alu_pipe3.v             三级流水变体（可选，做迭代对比用）
fir_alu_pipe4.v             四级流水变体（可选）
tb_fir_alu_pipe.v           testbench（延迟参数化，同一份验所有深度）
fir_alu.sdc                 时序约束（DC 和 PT 共用）
alu_dc.tcl                  综合脚本
alu_pt.tcl                  时序/功耗脚本
sweep.sh                    参数扫描脚本
check_tcl.tcl               本地语法自检（可选，见 2.5）
```

一条命令打包：

```bash
cd "/d/Columbia/4823 Logic/64-tap FIR filter"     # 本地
tar czf r2_server.tgz \
    rtl/fir_alu.v rtl/alt/fir_alu_pipe3.v rtl/alt/fir_alu_pipe4.v \
    tb/tb_fir_alu_pipe.v \
    syn/course/fir_alu.sdc syn/course/alu_dc.tcl syn/course/alu_pt.tcl \
    syn/course/sweep.sh
scp r2_server.tgz <你的账号>@<服务器>:
```

---

## 2. 上来先做环境检查

登录服务器后，**先别急着跑脚本**，把这四件事确认掉，否则后面每一步都会卡在路径上。

```bash
# 2.1 工具在不在，什么版本
which dc_shell pt_shell vcs
dc_shell -version 2>/dev/null | head -2
pt_shell -version 2>/dev/null | head -2

# 2.2 课程库在哪。这是整件事最关键的一步。
#     TA 会给你一个目录，里面是 .db（DC/PT 用）和 .lib（可读）文件。
echo $SYNOPSYS              # 有些课会预先设好
ls /path/to/course/lib      # 你自己知道的那个路径

# 2.3 库的工艺角有几个
ls /path/to/course/lib/*.db
#     通常有 tt / ss / ff 三档。报告用 tt（typical），
#     ss 和 ff 留给后面 report 4 讨论 corner。

# 2.4 备份一个典型库文件名，后面要写进脚本
LIB=$(ls /path/to/course/lib/*tt*.db | head -1)
echo "TARGET_LIB = $LIB"
```

把 `$LIB` 的**完整路径**记下来，下一步要填。

---

## 2.5 上传前先在本地验一遍脚本语法

DC 报一次语法错要重跑十几分钟。传上去之前，在本地（或服务器上随便哪台有 `tclsh` 的机器）先过一遍：

```bash
tclsh syn/course/check_tcl.tcl \
    syn/course/fir_alu.sdc syn/course/alu_dc.tcl syn/course/alu_pt.tcl
```

它把所有 Synopsys 命令打桩，然后执行脚本，只为了抓括号不配对、`expr` 写错、变量拼错这类问题。输出三个 `OK` 就说明语法层面没问题。

它**不检查**命令是否真实存在，也不检查时序能不能收敛。跑通不代表 DC 能跑通。

当前状态：三个文件都是 `OK`（92 个命令被打桩，rc=0）。

---

## 3. 填三个变量

打开 `fir_alu.sdc` 和 `alu_dc.tcl`，只需要改文件顶部这几行：

```tcl
# alu_dc.tcl
set LIB_DIR   "/path/to/course/lib"        # ← 改这里
set TARGET_LIB "$LIB_DIR/xxxx_tt.db"       # ← 和 2.4 的输出一致
set DRV_CELL   "BUF_X1"                    # ← 改这里，见下
```

**`DRV_CELL` 是什么**：一个驱动能力最小的 buffer，用来描述输入端口由什么驱动。库不同名字不同，常见写法 `BUF_X1` / `BUFFD1BWP` / `BUF_X2`。

查法：

```bash
# 在你的库里搜一个最小的 buffer
grep -m5 -E "^\s*cell\s*\(\s*[A-Za-z0-9_]*BUF" /path/to/course/lib/*.lib
```

如果实在找不到，或者库里没有明显的 buffer，把 `set_driving_cell` 那一行注释掉。它只影响输入端口的 transition 假设，不影响功能，D 类容错。

---

## 4. 第一步：DC 综合

```bash
mkdir -p out
dc_shell -f alu_dc.tcl 2>&1 | tee out/dc.log
```

跑完应该看到 `out/` 下面有：

```
fir_alu_nl.v      门级网表        ← 第 3 条的交付物
fir_alu.sdf       延时标注        ← 门级仿真要用
fir_alu.sdc       实际使用的约束
dc_area.rpt       面积
dc_timing.rpt     时序路径
dc_qor.rpt        QoR 汇总
dc_power.rpt      综合后的初步功耗（不是最终，最终用 PT）
dc_check.rpt      设计规则检查
```

### 立刻要看的三件事

**① 有没有报错。** 有 `Error:` 就别往下走。

**② 面积。** `dc_area.rpt` 里 `Total cell area`。记下来，单位要看库里是 µm² 还是门数（gate equivalent）。

**③ 时序 slack —— 这一条决定后面所有事。**

```bash
grep -A3 "slack" out/dc_timing.rpt | head -20
```

- `slack (MET)` 且数值为正 → 800 MHz 在课程库上**收敛**。太好了，架构不用改，继续第 5 步。
- `slack (VIOLATED)` → 800 MHz 不收敛。**不要立刻加大约束硬顶**，先看临界路径起止点：

```bash
head -8 out/dc_timing.rpt     # Startpoint / Endpoint 是什么
```

如果 Startpoint 是 `xg` 或 `cg` 端口、或者乘积寄存器，说明瓶颈在乘法器 —— 这和我在本地量到的结论一致（那边 1.70 ns 全是乘法器）。**这时候才需要三级或四级流水变体**，跳到第 7 步。

如果 Startpoint 和 Endpoint 都是普通寄存器且路径穿过加法树和累加器，那用 `fir_alu_pipe3.v` 就能救。

### 换变体怎么跑

```bash
# 三级流水
dc_shell -f alu_dc.tcl -x "set RTL_FILE fir_alu_pipe3.v; set TOP fir_alu_pipe3; \
                            set OUT_DIR out/p3"
```

或者直接改 `alu_dc.tcl` 顶部三个变量。**每次换变体换一个 `OUT_DIR`**，别互相覆盖。

---

## 5. 第二步：门级仿真（证明综合没改坏逻辑）

这一步单独做，不要跳过。命令取决于服务器上是 VCS 还是 Questa。

### VCS

```bash
vcs -full64 -sverilog +v2k \
    -y /path/to/course/lib/verilog +libext+.v \
    out/fir_alu_nl.v \
    tb_fir_alu_pipe.v \
    -o simv_gl 2>&1 | tee out/gl_compile.log

./simv_gl +LAT=2 2>&1 | tee out/gl_sim.log
```

要点：

- `-sverilog` 是必须的。testbench 里用了 `void'($value$plusargs(...))` 和 `automatic task`，是 SystemVerilog 语法。**RTL 本身仍然是纯 Verilog-2001，不需要 `-sverilog`。**
- `-y ... +libext+.v` 告诉仿真器去哪里找标准单元的行为模型。课程库通常自带一个 `*.v` 单元库文件，如果目录里只有一个大文件，直接把它列出来代替 `-y`：

```bash
vcs -full64 -sverilog +v2k out/fir_alu_nl.v tb_fir_alu_pipe.v \
    /path/to/course/lib/xxxx_cells.v -o simv_gl
```

- `+LAT=2` 要和综合的那个变体对应（三级用 `+LAT=3`，四级用 `+LAT=4 +LAT_ACC=2`）。
- **不要加 SDF**。这一轮是纯功能等价性检查，加了 SDF 反而会引入时序违例导致的 X。

### Questa / ModelSim

```bash
vlog -sv +incdir+/path/to/course/lib \
     out/fir_alu_nl.v tb_fir_alu_pipe.v /path/to/course/lib/*cells*.v
vsim -c -do "run -all; quit" tb_fir_alu_pipe +LAT=2
```

### 通过标准

log 里必须出现：

```
 RESULT: PASS
```

并且 `outputs : 64 seen, 64 expected`。

如果出现 `FAIL acc` 或 `FAIL y`，说明网表和 RTL 不等价。九成是库单元模型和 `nl.v` 版本不一致（比如库更新过），或者 `+LAT` 填错了。

---

## 6. 第三步：带 SDF 的门级仿真（可选但建议）

这一步验证的是"加上真实延时后仍然对"，比第 5 步更强，但不是作业硬性要求。有时间就做。

```bash
vcs -full64 -sverilog +v2k \
    -y /path/to/course/lib/verilog +libext+.v \
    out/fir_alu_nl.v tb_fir_alu_pipe.v \
    -o simv_sdf

./simv_sdf +LAT=2 +sdfverbose \
    -sdf max:tb_fir_alu_pipe.dut:out/fir_alu.sdf 2>&1 | tee out/gl_sdf.log
```

`max:` 表示用最坏延时。如果这一步 FAIL 但第 5 步 PASS，说明时序不收敛 —— 回到第 4 步看 slack。

---

## 7. 第四步：生成 VCD（给功耗用）

**这一步的顺序很重要**：VCD 必须来自**门级网表**的仿真，不能来自 RTL 仿真。PT 读 VCD 时是按网表里的节点名去匹配的，RTL 仿真的信号名对不上。

用**带限激励**，不要用白噪声。白噪声每个周期几乎所有节点都翻转，功耗会被严重高估。

```bash
./simv_gl +LAT=2 +REAL +NG=512 +VCD 2>&1 | tee out/vcd_run.log
ls -la sim/alu_LAT2.vcd
```

- `+REAL` 切换到带限信号 + 64 阶低通系数
- `+NG=512` 跑 512 个 tap group（64 个输出样本）
- VCD 文件名由 `LAT` 自动决定，两级就是 `alu_LAT2.vcd`

**跑两个版本**，报告里对比着写：

```bash
# 版本 A：真实活动
./simv_gl +LAT=2 +REAL +NG=512 +VCD
mv sim/alu_LAT2.vcd out/vcd_real.vcd

# 版本 B：白噪声，作为上界
./simv_gl +LAT=2 +NG=512 +VCD
mv sim/alu_LAT2.vcd out/vcd_noise.vcd
```

---

## 8. 第五步：PrimeTime 时序

先只跑时序，确认能收敛，再叠加功耗。

```bash
pt_shell -f alu_pt.tcl 2>&1 | tee out/pt.log
```

脚本里已经包含了一步一步收紧周期的循环（2.50 → 1.25 ns），会打印：

```
period 2.50 ns  wns  0.81
period 2.20 ns  wns  0.42
period 1.80 ns  wns -0.11
```

**最后一个 wns ≥ 0 的周期就是 Fmax。** 记下来。

输出：

```
pt_timing.rpt     时序路径（带 net 和 transition）
pt_violators.rpt  所有违例
pt_clock.rpt      时钟质量
pt_area.rpt       面积（和 DC 的对一下，应该一致）
```

### 报告里要摘的数字

从 `pt_timing.rpt` 里取：

- Startpoint / Endpoint
- Data arrival time
- Data required time
- slack
- 路径上的逻辑级数（`grep -c` 一下行数）

这四个数构成一张"临界路径剖面"表，比只写一个 Fmax 有说服力得多。

---

## 9. 第六步：PrimeTime PX 功耗

前提：第 7 步的 VCD 已经在手上。

`alu_pt.tcl` 里已经写好：

```tcl
read_vcd out/vcd_real.vcd -strip_path tb_fir_alu_pipe/dut
update_power
report_power -verbose -hierarchy > out/pt_power_vcd.rpt
```

跑同一份脚本即可，或者单独跑：

```bash
pt_shell -x "set VCD out/vcd_real.vcd" -f alu_pt.tcl
```

### 要点

**`-strip_path` 必须和仿真里的实例路径一致。** `tb_fir_alu_pipe` 里 DUT 实例名是 `dut`，所以是 `tb_fir_alu_pipe/dut`。如果改了 TB 的实例名，这里也要改。

**三个功耗数字都要：**

| 项 | 来源 | 用途 |
|---|---|---|
| Switching | `report_power` 的 switching 一栏 | 和我的开关电容模型对比 |
| Internal | internal 一栏 | 通常占比最大 |
| Leakage | leakage 一栏 | 45nm 下占比小，但要报 |
| **Total** | total 一栏 | 报告主数字 |

**再跑一遍无 VCD 的版本做对照**，证明"用 VCD 精确估计"这件事确实有意义：

```tcl
reset_switching_activity
set_switching_activity -static_probability 0.5 -toggle_rate 0.2 [all_inputs]
propagate_switching_activity
update_power
report_power > out/pt_power_flat.rpt
```

报告里写："默认翻转率估计 X mW，VCD 标注后 Y mW，差 Z%"。

---

## 10. 第七步：迭代（作业第 5 条）

拿到第一轮数字之后，按这个顺序做，每一步只改一个变量：

### 迭代 1：参数扫描（不用改 RTL）

```bash
bash sweep.sh
```

脚本会跑 PW ∈ {16,20,24,32} × ACCW ∈ {26,32} 八组，每组输出面积 + Fmax。

**要回答的问题**：20 bit 乘积在时序上是不是真的比 16 bit 差很多？如果 16 bit 面积明显更小且 Fmax 更高，而 Report 1 已经证明 16 bit 的精度够（峰值误差 0.693 LSB），那就换 16 bit。

### 迭代 2：流水深度（改 RTL 文件）

```bash
for v in "fir_alu.v fir_alu 2" "fir_alu_pipe3.v fir_alu_pipe3 3" \
         "fir_alu_pipe4.v fir_alu_pipe4 4"; do
    set -- $v
    dc_shell -f alu_dc.tcl -x "set RTL_FILE $1; set TOP $2; set OUT_DIR out/pipe$3"
done
```

每个变体都要重跑一遍门级仿真（第 5 步）—— 换流水深度改的是寄存器位置，必须重新证明功能正确。

**要回答的问题**：第几级之后加寄存器不再带来 Fmax 提升？我在本地量到的是"三级之后完全没用，因为瓶颈变成乘法器本身"，你那边如果也是这个形状，这就是一条可以写进报告的结论。

### 迭代 3：如果乘法器是瓶颈

到这一步说明外面切流水已经到头了。两条路，都要写进报告：

- **A. 乘法器内部切流水**：Booth 编码 + 部分积树 + 最终 CPA 前加一级寄存器。吞吐仍然是一拍一组，只加延迟。改动大，但保持八乘法器架构。
- **B. 增加并行度**：十六个乘法器，四拍覆盖 64 tap。面积翻倍，而面积在 FOM 分母上。

**不必在 Report 2 里真的实现 A 或 B**。作业第 5 条要的是"迭代到满意，必要时更新架构"，把数据和判断写清楚就够。真正实现留给 Report 4。

---

## 11. 回传清单

跑完之后把这些文件打包发回来，我改论文里的数字：

```bash
tar czf r2_results.tgz \
    out/dc.log out/dc_area.rpt out/dc_timing.rpt out/dc_qor.rpt \
    out/gl_sim.log out/gl_sdf.log \
    out/pt_timing.rpt out/pt_violators.rpt \
    out/pt_power_vcd.rpt out/pt_power_flat.rpt out/pt_power_hier.rpt \
    out/sweep.csv \
    out/fir_alu_nl.v
```

**最重要的是 `out/dc_timing.rpt` 和 `out/pt_power_vcd.rpt`。** 有这两个我就能把论文改完。

---

## 12. 常见坑

| 现象 | 原因 | 处理 |
|---|---|---|
| `Can't find design 'fir_alu'` | `search_path` 没含当前目录 | 脚本里 `set search_path [list . $LIB_DIR]`，确认从脚本所在目录启动 |
| `Unable to resolve reference to BUF_X1` | 库不叫这个名字 | 注释掉 `set_driving_cell` |
| 门级仿真全是 X | SDF 时序违例 | 第 5 步不带 SDF；或 `-sdf max:` 改成 `typ:` |
| 门级仿真 `Unknown module type` | 单元模型没编进去 | 补 `-y` 路径，或直接列出 `*cells*.v` |
| PT 读 VCD 报 `no matching net` | `-strip_path` 错了 | 改成 `tb_fir_alu_pipe/dut` |
| PT 功耗全是 0 | VCD 里没有这个实例的活动 | 检查 VCD 是门级仿真产生的，不是 RTL |
| DC `link` 报找不到库单元 | `link_library` 少了 `"*"` | 脚本里是 `concat "*" $LINK_LIB`，别删引号 |
| `elaborate` 参数报错 | 参数名大小写 | 用 `-parameters "P=8, PW=20, ACCW=32"`，和 RTL 里的名字完全一致 |

---

## 13. 一页速查

```bash
# 0. 环境
which dc_shell pt_shell vcs ; LIB=$(ls /path/to/lib/*tt*.db)

# 1. 改 alu_dc.tcl 顶部：LIB_DIR / TARGET_LIB / DRV_CELL

# 2. 综合
dc_shell -f alu_dc.tcl 2>&1 | tee out/dc.log
grep -A3 slack out/dc_timing.rpt | head

# 3. 门级仿真（功能）
vcs -full64 -sverilog +v2k -y $LIBDIR +libext+.v \
    out/fir_alu_nl.v tb_fir_alu_pipe.v -o simv_gl
./simv_gl +LAT=2 | grep RESULT

# 4. VCD（带限）
./simv_gl +LAT=2 +REAL +NG=512 +VCD
mv sim/alu_LAT2.vcd out/vcd_real.vcd

# 5. PT 时序 + 功耗
pt_shell -f alu_pt.tcl 2>&1 | tee out/pt.log

# 6. 打包回传
tar czf r2_results.tgz out/*.rpt out/*.log out/sweep.csv
```

---

## 附：为什么本地的 yosys 那套在 Report 2 里是废的

我在本地搭的是 yosys 0.52 + ABC + OpenSTA + 开源 45nm 标准单元库（Nangate45）。它解决的是"我手上没有 DC 和 PT 时怎么拿到真实数字"，不是"Report 2 需要它"。

具体对应关系：

| 本地用的 | 在 Report 2 里的真实角色 | 服务器上怎么代替 |
|---|---|---|
| yosys + ABC | DC 的替代品 | dc_shell |
| OpenSTA | PrimeTime 的替代品 | pt_shell |
| `mk_sim_models.py`（从 liberty 生成单元行为模型） | 因为开源库没有现成 Verilog 模型才需要 | 课程库自带，不需要 |
| `power_est.py`（开关电容功耗估算） | PrimeTime PX 的替代品 | report_power + VCD |
| `cells_sim.v` | 门级仿真用的单元模型 | 课程库的单元 .v 文件 |
| verilator | 只是可选的 lint，作业没要求 | 不需要 |

唯一还成立的：**testbench**。`tb_fir_alu_pipe.v` 是延迟参数化的，两级三级四级都能验，服务器上直接能用，不用改。

以及一个认知：我本地量到的"乘法器是瓶颈"这个结论，在课程库上**大概率同样成立**（45nm 工艺下 16×16 乘法器就是那个量级），但**不要把本地数字写进报告**。你用 DC 跑一次，看临界路径的起点是不是乘法器，是就印证，不是就以你的为准。
