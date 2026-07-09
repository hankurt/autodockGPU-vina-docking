#!/bin/bash
## rigid ligand

rm -rf rec/grid_boxscale_* rec/*.pdbqt ligands/docking_rigid ligands/lig1_boxscale*
cd ligands/
ln -sf ../*rigid.pdbqt lig1.pdbqt
cd ../

cp *_rigid.pdb ref.pdb

# Run the unified docking script which handles both single and multiple receptors
bash $HOME/scripts/docking/docking.sh

rm ref.pdb

# The results are already organized by boxscale in the docking script
# Just create the final directory structure
mkdir -p ligands/docking_rigid

# Move all boxscale directories and rename them
for dim in 1.25 1.33 1.5 1.66
do
  if [ -d "ligands/lig1_boxscale_$dim" ]; then
    mv ligands/lig1_boxscale_$dim ligands/docking_rigid/$dim
  else
    echo "Warning: ligands/lig1_boxscale_$dim not found"
  fi
done

# Clean up the original lig1 directory if it exists
rm -rf ligands/lig1

# Generate summary files
# Check if we're in single or multiple receptor mode by looking at the directory structure
if [ -d "ligands/docking_rigid/1.25" ]; then
    # Check if subdirectories exist (indicating multiple receptor mode)
    if ls ligands/docking_rigid/1.25/*/ 1> /dev/null 2>&1; then
        # Multiple receptor mode
        echo "Generating summary for multiple receptors..."
        head -2 ligands/docking_rigid/1.*/sorted_RMSD.dat > docking_rigid_RMSD.dat
        head -2 ligands/docking_rigid/1.*/sorted_scoring.dat > docking_rigid_scoring.dat
    else
        # Single receptor mode
        echo "Generating summary for single receptor..."
        head -2 ligands/docking_rigid/1.*/sorted_RMSD.dat > docking_rigid_RMSD.dat
        head -2 ligands/docking_rigid/1.*/sorted_scoring.dat > docking_rigid_scoring.dat
    fi
fi