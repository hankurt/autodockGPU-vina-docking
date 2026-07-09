# AutoDock-GPU / Vina binding-site docking

Scripts to dock a ligand into a receptor with **AutoDock** (GPU / AutoGrid) or
**AutoDock Vina**, using a binding-site box derived from the pocket, and to
score the poses by RMSD to a reference.

> **Scope.** The AutoDock/Vina half of a larger docking project; the HADDOCK and
> GNINA workflows are in separate repositories.

---

## Requirements

- **[MGLTools](https://ccsb.scripps.edu/mgltools/)** (receptor/ligand prep, `prepare_*` utilities)
- **[AutoDock](https://autodock.scripps.edu/)** (`autogrid4` + AutoDock-GPU) and/or **[AutoDock Vina](https://vina.scripps.edu/)**
- **VMD** (box definition, RMSD)

Set the tool locations at the top of the docking scripts (or export them):

```bash
export MGLTOOLS=/path/to/mgltools_x86_64Linux2_1.5.7
export AUTOGRID=/path/to/autogrid4      # docking_autodock.sh
export VINA=/path/to/vina               # docking_vina.sh
```

---

## Scripts

| Script | Purpose |
|---|---|
| [`bs_dim_center.tcl`](bs_dim_center.tcl) | VMD: compute the binding-site box **center and dimensions** from a pocket selection |
| [`docking_autodock.sh`](docking_autodock.sh) | Full AutoDock (AutoGrid + AutoDock-GPU) run; iterates over several box scales |
| [`docking_vina.sh`](docking_vina.sh) | Full AutoDock Vina run (configurable exhaustiveness / modes / energy range) |
| [`run_docking_rigid.sh`](run_docking_rigid.sh) | Wrapper: rigid-ligand docking |
| [`run_docking_flex.sh`](run_docking_flex.sh) | Wrapper: flexible-ligand docking |
| [`run_docking_rigid-flex.sh`](run_docking_rigid-flex.sh) | Run both rigid and flexible in sequence |
| [`reorder_ref_to_autodock.tcl`](reorder_ref_to_autodock.tcl) | Reorder reference PDB atoms to AutoDock's atom order (for correct RMSD) |
| [`calc_RMSD_lig-complex.tcl`](calc_RMSD_lig-complex.tcl) | VMD: ligand / complex RMSD of docked poses vs a reference |

---

## Workflow

```
1. bs_dim_center.tcl        -> box center + dimensions for the pocket
2. docking_autodock.sh      -> AutoDock poses (box scales 1.25 / 1.33 / 1.5 / 1.66)
   or docking_vina.sh       -> Vina poses
   (run_docking_rigid/flex/rigid-flex.sh wrap the rigid vs flexible cases)
3. reorder_ref_to_autodock.tcl + calc_RMSD_lig-complex.tcl -> RMSD to reference
```

- `docking_autodock.sh` sweeps several **box scale factors** so you can pick the
  box size that best captures the pocket without over-inflating the search space.
- `docking_vina.sh` exposes Vina's `EXHAUSTIVENESS`, `NUM_MODES` and
  `ENERGY_RANGE` near the top.

---

## License

MIT - see [LICENSE](LICENSE).
