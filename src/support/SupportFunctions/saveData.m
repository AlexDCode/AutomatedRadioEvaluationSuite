function fullFilename = saveData(combinedData, combinedNames, header, fileName)
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % DESCRIPTION:
    % This function saves test data to either a CSV or Excel (.xlsx) file, depending on size and user selection. If
    % the data exceeds Excel's row/column limits, only the CSV option is offered.
    %
    % INPUT:
    %   combinedData  - Either a table or a cell array of measurement vectors (e.g., {frequency, gain, ...}).
    %   combinedNames - Cell array of variable names corresponding to the data (e.g., {'Frequency (Hz)', 'Gain (dB)', ...}).
    %   header        - (Optional) metadata rows (cell array, from buildMeasurementHeader). When given, they are
    %                   written first, then a line "DATA", then the table, so readMeasurementHeader can find
    %                   where the data starts.
    %   fileName      - (Optional) full path to save to. When given, no save dialog opens (used by the tests).
    %
    % OUTPUT:
    %   fullFilename  - Full path to the saved file, or an empty string if the user cancels the save dialog.
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    
    % Set Excel format limits.
    EXCEL_MAX_ROWS = 1048576;  
    EXCEL_MAX_COLUMNS = 16384;

    % Handle missing optional arguments.
    if nargin < 2
        combinedNames = '';
    end
    if nargin < 3
        header = {};
    end
    if nargin < 4
        fileName = '';
    end
    
    % Convert input to table if needed.
    if istable(combinedData)
        dataTable = combinedData;
    else
        dataTable = array2table(combinedData, 'VariableNames', combinedNames);
    end

    % n-port long/tidy results (Quantity/Value columns) are written in the
    % compact TWO-HEADER-ROW wide layout (nportLongToWide): one row per
    % (theta,phi,freq), each (S-parameter, quantity) a column. Everything else
    % keeps the plain single-header writetable path. Pivot once here and reuse.
    % A metadata header (written above a DATA line) also needs the cell path.
    [wideCell, writeAsCell] = measurementFileCell(dataTable, header);
    if writeAsCell
        nRows = size(wideCell, 1);
        nCols = size(wideCell, 2);
    else
        nRows = height(dataTable);
        nCols = width(dataTable);
    end

    % Check if data exceeds Excel limits.
    passedExcelLimit = nRows >= EXCEL_MAX_ROWS || nCols > EXCEL_MAX_COLUMNS;

    % Prompt user for save location, unless the caller gave one.
    try
        if ~isempty(fileName)
            [path, name, ext] = fileparts(char(fileName));
            filename = [name ext];
        elseif passedExcelLimit
            % Prompt the user to save the data into a CSV file
            [filename, path] = uiputfile({'*.csv', 'CSV Files (*.csv)';}, 'Save Data As');
        else
            % Prompt the user to save the data into a CSV or Excel file
            [filename, path] = uiputfile({'*.csv', 'CSV Files (*.csv)';'*.xlsx', 'Excel Files (*.xlsx)'}, 'Save Data As');
        end
    catch ME
        error('Save dialog was canceled.')
    end

    % Handle the user cancelling the saving prompt.
    if isequal(filename, 0) || isequal(path, 0)
        fullFilename = '';

        % Define a directory called 'ARES' in the userpath.
        ARESDirectory = fullfile(userpath, 'ARES');

        % Save backup
        backupFile = fullfile(ARESDirectory, 'measurement_backup.csv');
        if writeAsCell
            writecell(wideCell, backupFile);
        else
            writetable(dataTable, backupFile);
        end
        disp("Backup file saved at " + string(backupFile))
        error("Save dialog was canceled. Backup file saved at " + string(backupFile))

        return;
    end

    % Build full path and save the data.
    fullFilename = fullfile(path, filename);
    if writeAsCell
        writecell(wideCell, fullFilename);
    else
        writetable(dataTable, fullFilename);
    end
    disp(['Data saved to: ', fullFilename]);
end