#!/bin/bash

# ============================ CONFIG ================================
# Point these at your local installs (edit for your environment).
MGLTOOLS="${MGLTOOLS:-$HOME/mgltools_x86_64Linux2_1.5.7}"   # MGLTools root
VINA="${VINA:-vina}"                                         # AutoDock Vina binary
# ===================================================================

# Cluster module setup (edit or remove for your environment):
# source /etc/modules.sh

# MGLTools environment
source ${MGLTOOLS}/bin/mglenv.sh
dir=${MGLTOOLS}/MGLToolsPckgs/AutoDockTools/Utilities24

# Vina parameters
EXHAUSTIVENESS=32
NUM_MODES=10
ENERGY_RANGE=10
NUM_CPU=8

# Define box scales to iterate through
BOXSCALES=(0.8 1.0)

# Save starting directory
START_DIR=$(pwd)

# Function to check required files
check_required_files() {
    local missing_files=0
    
    if [ ! -f "${START_DIR}/bs_dim_center.tcl" ]; then
        echo "Error: bs_dim_center.tcl not found in ${START_DIR}"
        missing_files=1
    fi
    
    # Check if ref.pdb exists (for redocking mode)
    if [ -f "${START_DIR}/ref.pdb" ]; then
        REDOCKING_MODE=1
        if [ ! -f "${START_DIR}/calc_RMSD_lig-complex.tcl" ]; then
            echo "Error: calc_RMSD_lig-complex.tcl not found in ${START_DIR}"
            missing_files=1
        fi
    else
        REDOCKING_MODE=0
        if [ -f "${START_DIR}/holo_processed_complex.pdb" ] && [ -f "${START_DIR}/calc_RMSD_lig-complex.tcl" ]; then
            RMSD_AVAILABLE=1
        else
            RMSD_AVAILABLE=0
            echo "Note: RMSD calculation will be skipped (missing holo_processed_complex.pdb or calc_RMSD_lig-complex.tcl)"
        fi
    fi
    
    return $missing_files
}

# Function to count receptors
count_receptors() {
    local count=0
    for rec_file in ${START_DIR}/rec/*.pdb; do
        if [ -f "$rec_file" ]; then
            ((count++))
        fi
    done
    echo $count
}

# Check required files
if ! check_required_files; then
    exit 1
fi

# Determine if single or multiple receptor mode
NUM_RECEPTORS=$(count_receptors)
if [ $NUM_RECEPTORS -eq 0 ]; then
    echo "Error: No PDB files found in rec directory"
    exit 1
elif [ $NUM_RECEPTORS -eq 1 ]; then
    echo "Single receptor mode detected"
    SINGLE_RECEPTOR_MODE=1
else
    echo "Multiple receptor mode detected ($NUM_RECEPTORS receptors)"
    SINGLE_RECEPTOR_MODE=0
fi

echo "Vina parameters: exhaustiveness=$EXHAUSTIVENESS, num_modes=$NUM_MODES, energy_range=$ENERGY_RANGE"

# Main docking loop for each ligand
cd ${START_DIR}/ligands
for ligand_file in *.pdbqt; do
    if [ ! -f "$ligand_file" ]; then
        echo "No PDBQT files found in ligands directory"
        continue
    fi
    
    ligand_base="${ligand_file%.*}"
    echo "Processing ligand: $ligand_file"
    
    # Loop through each box scale
    for boxscale in "${BOXSCALES[@]}"; do
        echo "=========================================="
        echo "Processing ligand $ligand_file with boxscale $boxscale"
        echo "=========================================="
        
        # Create boxscale-specific directory for this ligand
        ligand_dir="${ligand_base}_boxscale_${boxscale}"
        mkdir -p ${START_DIR}/ligands/$ligand_dir
        
        # Process each receptor with current boxscale
        for rec_file in ${START_DIR}/rec/*.pdb; do
            if [ ! -f "$rec_file" ]; then
                echo "No PDB files found in rec directory"
                continue
            fi
            
            rec_name=$(basename "$rec_file" .pdb)
            echo "  Processing receptor: $rec_name"
            
            # Go to rec directory to prepare receptor and get box dimensions
            cd ${START_DIR}/rec
            
            # VMD for box calculation
            vmd -dispdev none $rec_file -e ${START_DIR}/bs_dim_center.tcl
            
            # Check if bs_dimension.dat was created
            if [ ! -f "bs_dimension.dat" ]; then
                echo "Error: bs_dimension.dat not created by VMD"
                continue
            fi
            
            # Read grid points and center from bs_dimension.dat
            # bs_dimension.dat: line1 = dimensions (grid points), line2 = center coordinates
            raw_pts=$(head -n 1 bs_dimension.dat)
            cnt=$(tail -n 1 bs_dimension.dat)
            
            # Convert grid points to Angstroms and apply box scale
            # AutoDock grid points with 0.375 A spacing: size_angstrom = npts * 0.375
            size_x=$(echo "$raw_pts" | awk -F',' -v scale="${boxscale}" '{printf "%.2f", $1 * 0.375 * scale}')
            size_y=$(echo "$raw_pts" | awk -F',' -v scale="${boxscale}" '{printf "%.2f", $2 * 0.375 * scale}')
            size_z=$(echo "$raw_pts" | awk -F',' -v scale="${boxscale}" '{printf "%.2f", $3 * 0.375 * scale}')
            
            # Parse center coordinates
            center_x=$(echo "$cnt" | awk -F',' '{printf "%.4f", $1}')
            center_y=$(echo "$cnt" | awk -F',' '{printf "%.4f", $2}')
            center_z=$(echo "$cnt" | awk -F',' '{printf "%.4f", $3}')
            
            echo "  Box size: ${size_x} x ${size_y} x ${size_z} A (scale ${boxscale})"
            echo "  Box center: ${center_x}, ${center_y}, ${center_z}"
            
            # Clean up bs_dimension.dat
            rm -f bs_dimension.dat
            
            # Prepare receptor PDBQT (only once, not for each boxscale)
            if [ ! -f ${rec_name}.pdbqt ]; then
                echo "  Preparing receptor PDBQT..."
                python $dir/prepare_receptor4.py -r $rec_file -o ${rec_name}.pdbqt -U nphs_lps_nonstdres -A checkhydrogens
            fi
            
            # Go to ligand directory for docking
            cd ${START_DIR}/ligands/$ligand_dir
            
            # Set up working directory based on mode
            if [ $SINGLE_RECEPTOR_MODE -eq 0 ]; then
                mkdir -p ${rec_name}
                cd ${rec_name}
            fi
            
            # Define output file
            vina_out="${rec_name}_out.pdbqt"
            vina_log="${rec_name}_vina.log"
            
            # Run Vina
            echo "  Running Vina docking..."
            $VINA \
                --receptor ${START_DIR}/rec/${rec_name}.pdbqt \
                --ligand ${START_DIR}/ligands/$ligand_file \
                --center_x ${center_x} \
                --center_y ${center_y} \
                --center_z ${center_z} \
                --size_x ${size_x} \
                --size_y ${size_y} \
                --size_z ${size_z} \
                --exhaustiveness ${EXHAUSTIVENESS} \
                --num_modes ${NUM_MODES} \
                --energy_range ${ENERGY_RANGE} \
                --cpu ${NUM_CPU} \
                --out ${vina_out} \
                --log ${vina_log} \
                2>&1 | tee ${rec_name}_stderr.log
            
            # Check if docking was successful
            if [ -f ${vina_out} ]; then
                echo "  Docking completed successfully"
            else
                echo "  Warning: ${vina_out} not found, docking may have failed"
                echo "  Current directory: $(pwd)"
                ls -la 2>/dev/null
                if [ $SINGLE_RECEPTOR_MODE -eq 0 ]; then
                    cd ..
                fi
                continue
            fi
            
            # Extract scoring results from Vina log
            echo "  Extracting scoring results..."
            grep -A 100 "^-----" ${vina_log} | grep "^ *[0-9]" | head -${NUM_MODES} > ${rec_name}_scores.dat
            
            # Process docking results: split Vina output into individual poses
            echo "  Processing docking results..."
            
            # Copy receptor file to current directory
            cp ${START_DIR}/rec/${rec_name}.pdb ./
            
            # Split multi-model PDBQT into individual PDB poses
            csplit -z -f ${rec_name}_pose ${vina_out} '/^MODEL/' '{*}'
            
            n=1
            for i in ${rec_name}_pose*; do
                if [ -f "$i" ]; then
                    # Convert PDBQT pose to PDB (strip PDBQT-specific columns)
                    grep -E "^(ATOM|HETATM)" "$i" | cut -c1-66 > "${rec_name}_pose${n}.pdb"
                    rm "$i"
                    # Create receptor-ligand complex
                    (grep -v "END" ${rec_name}.pdb && cat "${rec_name}_pose${n}.pdb" && echo "END") > ${rec_name}_complex${n}.pdb
                    cat ${rec_name}_complex${n}.pdb >> complex_${rec_name}.pdb
                    rm ${rec_name}_complex${n}.pdb
                    ((n++))
                fi
            done
            
            # Clean up
            rm -f ${rec_name}.pdb ${rec_name}_pose*.pdb
            
            # RMSD calculation
            if [ -f complex_${rec_name}.pdb ]; then
                echo "  Calculating RMSD..."
                mkdir -p ${rec_name}_rmsd/
                
                if [ $REDOCKING_MODE -eq 1 ]; then
                    cp ${START_DIR}/ref.pdb ${START_DIR}/calc_RMSD_lig-complex.tcl ./complex_${rec_name}.pdb ${rec_name}_rmsd/
                    cd ${rec_name}_rmsd/
                    mv complex_${rec_name}.pdb complex.pdb
                    vmd -dispdev none -e calc_RMSD_lig-complex.tcl
                elif [ $RMSD_AVAILABLE -eq 1 ]; then
                    cp ${START_DIR}/holo_processed_complex.pdb ${START_DIR}/calc_RMSD_lig-complex.tcl ./complex_${rec_name}.pdb ${rec_name}_rmsd/
                    cd ${rec_name}_rmsd/
                    mv complex_${rec_name}.pdb complex.pdb
                    vmd -dispdev none -e calc_RMSD_lig-complex.tcl
                fi
                
                if [ -f RMSD.dat ]; then
                    mv RMSD.dat ../RMSD_complex_${rec_name}.dat
                fi
                cd ../
                rm -rf ${rec_name}_rmsd/
            fi
            
            # Return to parent directory if in multiple receptor mode
            if [ $SINGLE_RECEPTOR_MODE -eq 0 ]; then
                cd ..
            fi
        done
        
        # Generate sorted results for this boxscale
        echo "  Generating sorted results..."
        cd ${START_DIR}/ligands/$ligand_dir
        
        if [ $SINGLE_RECEPTOR_MODE -eq 1 ]; then
            if ls RMSD_complex* 1> /dev/null 2>&1; then
                grep '' RMSD_complex* | awk '{printf("%s\t %.5f\n", $1, $2);}' | sort -nk2 > sorted_RMSD.dat
            fi
            # Extract Vina scores: mode, affinity, rmsd_lb, rmsd_ub
            if ls *_scores.dat 1> /dev/null 2>&1; then
                for f in *_scores.dat; do
                    rec=$(basename "$f" _scores.dat)
                    awk -v rec="$rec" '{printf("%s\tmode_%d\t%.1f\t%.3f\t%.3f\n", rec, $1, $2, $3, $4)}' "$f"
                done | sort -t$'\t' -nk3 > sorted_scoring.dat
            fi
        else
            if ls */RMSD_complex* 1> /dev/null 2>&1; then
                grep '' */RMSD_complex* | awk '{printf("%s\t %.5f\n", $1, $2);}' | sort -nk2 > sorted_RMSD.dat
            fi
            if ls */*_scores.dat 1> /dev/null 2>&1; then
                for f in */*_scores.dat; do
                    rec_dir=$(dirname "$f")
                    rec=$(basename "$f" _scores.dat)
                    awk -v rec="$rec" '{printf("%s\tmode_%d\t%.1f\t%.3f\t%.3f\n", rec, $1, $2, $3, $4)}' "$f"
                done | sort -t$'\t' -nk3 > sorted_scoring.dat
            fi
        fi
    done
done

# Return to starting directory
cd $START_DIR
echo "=========================================="
echo "Vina docking completed for all boxscales"
echo "Mode: $([ $SINGLE_RECEPTOR_MODE -eq 1 ] && echo "Single receptor" || echo "Multiple receptors ($NUM_RECEPTORS)")"
echo "Parameters: exhaustiveness=$EXHAUSTIVENESS, num_modes=$NUM_MODES, energy_range=$ENERGY_RANGE"
echo "=========================================="
