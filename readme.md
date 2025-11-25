# 🧩 Forensic Project: LiME + Volatility 3

This project enables **RAM acquisition on Linux systems** using the **LiME (Linux Memory Extractor)** kernel module and analysis of dumps with **Volatility 3**.  
It is designed to work across multiple distributions (Debian/Kali, Fedora, CentOS, openSUSE, Arch, etc.) thanks to automated scripts.

---

## 📂 Project Structure

```
ram_dump_kali/
├── LIME/
│   ├── lime.sh              # Universal script to compile LiME and generate run_lime_*
│   ├── run_lime_file.sh     # Acquisition to file (ram.lime)
│   ├── run_lime_tcp.sh      # Acquisition over network (port 4444)
│   └── ram.lime             # Generated memory dump
└── VOLATILITY/
    ├── volatility.sh        # Universal script to install Volatility 3 and generate analyze_ram.sh
    ├── analyze_ram.sh       # Analysis script for the dump using Volatility 3
    ├── symbols/linux/       # Kernel symbol JSONs generated with dwarf2json
    ├── volatility-env/      # Python virtual environment with Volatility 3
    └── results/YYYYMMDD_HHMMSS/
        ├── pslist.txt
        ├── pstree.txt
        ├── lsmod.txt
        ├── sockstat.txt
        └── lsof.txt
```

---

## ⚙️ Requirements

- Linux with administrator privileges (sudo).  
- Internet connection to install dependencies.  
- Kernel headers and build tools (installed automatically by the scripts).  
- For advanced analysis: kernel debug packages (`System.map` and `vmlinux`) to generate symbols.

---

## 🚀 Step-by-step Usage

### 1. Compile LiME
Enter the `LIME` folder and run:

```bash
cd LIME
./lime.sh
```

This will:
- Detect your package manager and install dependencies.  
- Compile the LiME module against your current kernel.  
- Generate the helper scripts `run_lime_file.sh` and `run_lime_tcp.sh`.

---

### 2. Acquire Memory

- **To file:**
  ```bash
  ./run_lime_file.sh
  ```
  → Produces `ram.lime` in the `LIME` folder.

- **Over network:**
  ```bash
  ./run_lime_tcp.sh
  ```
  → Opens port 4444. On the receiving host:
  ```bash
  nc <IP> 4444 > ram.lime
  ```

---

### 3. Install Volatility 3

Enter the `VOLATILITY` folder and run:

```bash
cd ../VOLATILITY
./volatility.sh
```

This will:
- Install Python, pip, venv, git, dwarfdump, and Go depending on your distro.  
- Create a virtual environment and install Volatility 3.  
- Clone and build `dwarf2json` to generate kernel symbols.  
- Generate the `analyze_ram.sh` script.  

---

### 4. Analyze the Dump

Run:

```bash
./analyze_ram.sh ../LIME/ram.lime
```

This will automatically create a timestamped results folder:

```
VOLATILITY/results/YYYYMMDD_HHMMSS/
```

Inside you’ll find:
- `pslist.txt` → Active processes  
- `pstree.txt` → Process tree  
- `lsmod.txt` → Kernel modules  
- `sockstat.txt` → Open sockets  
- `lsof.txt` → Open files  

---

## 📌 Important Notes

- If Volatility shows *Unsatisfied requirement* errors, it means kernel symbols are missing or mismatched. Install the debug packages (`linux-image-dbg`, `kernel-debuginfo`, `linux-debug`) for your distribution.  
- The scripts are idempotent: re-running them won’t re-download or re-install if things are already present.  
- The virtual environment (`volatility-env`) ensures Volatility 3 runs consistently across distributions.  
- Results are always saved under `VOLATILITY/results/` with a timestamp, clean of progress indicators.

---

## 🛡️ Goal

This project provides a **complete and portable workflow** to:
1. Acquire RAM on Linux with LiME.  
2. Analyze dumps with Volatility 3.  
3. Store clean, organized results automatically.  

---
