function runAntennaMeasurement(app) 
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
    % DESCRIPTION:
    % This function executes a 2D antenna gain measurement sweep using a dual-axis positioner (Theta and Phi) and a
    % VNA. The function automates rotation, measurement, data logging, and visualization of antenna radiation patterns.
    % The sweep is performed across a user-defined frequency range and angular grid, capturing S-parameters 
    % and calculating gain, return loss, and path loss. Data is saved to the disk and loaded into the app for plotting.
    % Additionally the user is able to manually stop the test run from within the application. If an error occurs:
    %
    %   - The errors are caught, reported via the app interface, and saved to the error log.
    %   - Positioners are safely stopped in case of interruption or failure.
    %
    % INPUT:
    %   app - Application object that holds hardware interfaces, user settings, UI elements, and measurement parameters.
    %
    % OUTPUT:
    %   None  (Results are saved to the user's machine and updated in the application UI).
    %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

    % n-port dispatch: a non-legacy port map routes to the general n-port
    % measurement path; the legacy 2-port map (including the default when no
    % port-map UI exists yet) falls through to the original code below, which
    % stays bit-identical.
    try
        nportCfg = AntennaMeasurementConfig.fromApp(app);
        nportMap = nportCfg.PortMapping;
    catch
        nportMap = PortMap.empty;
    end
    if ~isempty(nportMap) && ~nportMap.isLegacyTwoPort()
        runNPortAntennaMeasurement(app, nportCfg);
        return;
    end

    % Initialize variables from the application.
    smoothingPoints = app.SmoothingPoints.Value;
    sweepPoints = app.VNASweepPoints.Value;

    % A 1-point sweep is never smoothed (1 = no smoothing).
    if ~AntennaMeasurementConfig.smoothingOn(smoothingPoints, sweepPoints)
        smoothingPoints = 1;
    end

    % Get table speed and theta angles.
    tableSpeed = app.TableSpeedSlider.Value;
    if strcmp(app.ThetaSingleSweepSwitch.Value,'Sweep')
        tableAngles = app.TableStartAngle.Value : app.TableStepAngle.Value : app.TableEndAngle.Value;
    else
        tableAngles = app.TableStartAngle.Value;
    end

    % Get tower speed and phi angles.
    towerSpeed = app.TowerSpeedSlider.Value;
    if strcmp(app.PhiSingleSweepSwitch.Value,'Sweep')
        towerAngles = app.TowerStartAngle.Value : app.TowerStepAngle.Value : app.TowerEndAngle.Value;
    else
        towerAngles = app.TowerStartAngle.Value;
    end
    
    % Create the parameters table to hold the measurement parameters, ordered
    % for the turntable's angle range.
    thetaRange = AntennaMeasurementConfig.thetaRangeFromApp(app);
    parametersTable = createAntennaParametersTable(tableAngles, towerAngles, thetaRange);

    % Always measure boresight (0,0), so the saved file can later serve as a
    % reference gain file (those are read at boresight).
    if ~any(parametersTable.("Theta (deg)") == 0 & parametersTable.("Phi (deg)") == 0)
        zeroRef = table(0, 0, 'VariableNames', ["Theta (deg)", "Phi (deg)"]);
        parametersTable = [zeroRef; parametersTable];
    end

    % A reference gain file (Reference Antenna tab) gives absolute gain.
    % Without one, a boresight-only run uses the two-antenna method (two
    % identical antennas; this is how reference gain files are made). Any
    % other run would save no gain, so confirm before anything moves.
    hasReference = ~isempty(app.ReferenceGainFile) && ~isempty(app.ReferenceGainFile.GaindBi);
    twoAntenna = ~hasReference && height(parametersTable) == 1;   % only (0,0)
    if ~hasReference && ~twoAntenna && ~confirmRunWithoutGain(app)
        return;
    end

    % Create the results table to hold the saved measurement data.
    totalPositions = height(parametersTable);
    totalMeasurements = totalPositions * sweepPoints;
    resultsTable = createAntennaResultsTable(totalMeasurements);

    try
        % Object-oriented instrument drivers. aresInstrument() returns the
        % right driver whether app.VNA / app.EMCenter are still raw visadev
        % handles or already migrated driver objects, so this works before
        % and after the ARES.mlapp connection layer is migrated.
        vna = aresInstrument(app.VNA, "VNA");
        pos = AntennaPositioner(aresInstrument(app.EMCenter, "Chamber"));
        pos.PollDelaySec = app.AntennaMeasurementDelayValueField.Value;
        pos.TimeoutSec   = 600;   % generous: a full-range rotation is slow
        pos.ThetaRange   = thetaRange;

        % Set speed of the turntable and tower.
        pos.setSpeeds(tableSpeed, towerSpeed);

        % Create a progress dialog to inform the user of the progress.
        d = uiprogressdlg(app.UIFigure, 'Title', 'Measurement Progress', 'Cancelable', 'on');
        measurementStartTime = datetime('now'); 
        tic; lastTime = toc; totalTime = 0;

        for i = 1:totalPositions
            % Update timing info.
            now = toc; 
            elapsedTime = now - lastTime; 
            totalTime = totalTime + elapsedTime; 
            lastTime = now;
            
            % Calculate progress and time estimates.
            progress = i / totalPositions;
            avgTime = totalTime / i;
            remainingTime = avgTime * (totalPositions - i);
            
            % Update dialog progress message.
            d.Value = progress;
            d.CancelText = 'Stop Test';
            d.Message = sprintf("Measurement Progress: %d%%\nElapsed Time: %s\nRemaining Time: %s", ...
                        round(100 * progress), ...
                        string(duration(0, 0, round(totalTime))), ...
                        string(duration(0, 0, round(remainingTime))));

            dataPts = (i - 1) * sweepPoints + (1:sweepPoints);

            % moveTo converts theta to the turntable's ThetaRange
            % (as-is for -180..180, mod 360 for 0..360).
            adjustedTheta = parametersTable.("Theta (deg)")(i);
            adjustedPhi = parametersTable.("Phi (deg)")(i);
            
            % Move the turntable and tower to specified position, then block
            % until both axes have arrived (*OPC?, DIR? and CP? all agree),
            % keeps the dialog responsive (OnPoll = drawnow), and stops both
            % axes if the user clicks Stop (CancelFcn). It honors the same
            % per-poll delay as before via pos.PollDelaySec.
            pos.moveTo(adjustedTheta, adjustedPhi);
            pos.waitUntilStill('CancelFcn', @() d.CancelRequested, ...
                               'OnPoll',    @() drawnow);

            % Exit the outer loop as well if stop was requested
            if d.CancelRequested
                % Check if any data has been recorded in the measurement.
                validIndices = resultsTable.("Frequency (MHz)") > 0;
                filteredResults = resultsTable(validIndices, :);

                % Save any data that might have been recorded.
                if height(filteredResults) > 0
                    % Ask the user if they want to save the collected data.
                    question = 'Do you want to save collected data?';
                    choice = uiconfirm(app.UIFigure, question, 'Stop Test', 'Options', {'Yes', 'No'}, 'DefaultOption', 1);

                    if strcmp(choice, 'Yes')
                        % Save the partial data (setup recorded in the file header).
                        fullFilename = saveData(filteredResults, '', ...
                            buildMeasurementHeader(app, PortMap.legacyTwoPort()));

                        % Load the saved data into the application.
                        if ~isempty(fullFilename)
                            loadData(app, 'Antenna', fullFilename);
                            
                            % Update dropdown values to match the data.
                            updateAntennaPlotDropdowns(app);
                            
                            % Plot with updated dropdown values.
                            plotAntenna2DRadiationPattern(app);
                        end
                    end
                end
                break;
            end

            % Small delay.
            pause(app.AntennaMeasurementDelayValueField.Value);

            % Get S-Parameters and Frequencies from VNA
            [SParameters_dB, SParameters_Phase, VNAFrequencies] = vna.measureSParameters(smoothingPoints);

            % Calculate gain: comparison-antenna method with a reference file,
            % two-antenna method for a boresight-only run without one. Otherwise
            % there is no absolute gain: the gain columns are left NaN and the
            % plots show the insertion loss as a relative pattern.
            if hasReference
                Gain_dBi = measureAntennaGain(VNAFrequencies, SParameters_dB{2}, app.setupSpacing, app.ReferenceGainFile.GaindBi, app.ReferenceGainFile.FrequencyMHz*1E6);
                AbsoluteGain_dBi = calculateAbsoluteAntennaGain(Gain_dBi, SParameters_dB{3});
            elseif twoAntenna
                Gain_dBi = measureAntennaGain(VNAFrequencies, SParameters_dB{2}, app.setupSpacing);
                AbsoluteGain_dBi = calculateAbsoluteAntennaGain(Gain_dBi, SParameters_dB{3});
            else
                Gain_dBi = nan(size(SParameters_dB{2}));
                AbsoluteGain_dBi = Gain_dBi;
            end

            resultsTable(dataPts, "Theta (deg)") = array2table(parametersTable.("Theta (deg)")(i)*ones(numel(dataPts),1));
            resultsTable(dataPts, "Phi (deg)") = array2table(parametersTable.("Phi (deg)")(i)*ones(numel(dataPts),1));
            resultsTable(dataPts, "Frequency (MHz)") = array2table(VNAFrequencies' / 1E6);
            resultsTable(dataPts, "Gain (dBi)") = array2table(Gain_dBi');
            resultsTable(dataPts, "Return Loss (dB)") = array2table(SParameters_dB{3}');
            resultsTable(dataPts, "Return Loss (deg)") = array2table(SParameters_Phase{3}');
            resultsTable(dataPts, "Return Loss Reference (dB)") = array2table(SParameters_dB{1}');
            resultsTable(dataPts, "Return Loss Reference (deg)") = array2table(SParameters_Phase{1}');
            resultsTable(dataPts, "Insertion Loss (dB)") = array2table(SParameters_dB{2}');
            resultsTable(dataPts, "Insertion Loss (deg)") = array2table(SParameters_Phase{2}');
            resultsTable(dataPts, "Absolute Gain (dBi)") = array2table(AbsoluteGain_dBi');
        end

        % Return turntable and tower to starting position.
        pos.moveTo(0, 0);

        % If the measurement was not canceled.
        if ~d.CancelRequested
            measurementEndTime = datetime('now');
            measurementDuration = measurementEndTime - measurementStartTime;
            
            % Log measurement completion time.
            logMeasurementTime(app, 'Antenna', measurementStartTime, measurementEndTime, measurementDuration, totalPositions);

            % Sort table by Theta, Phi, and Frequency before saving.
            sortedResults = sortrows(resultsTable, ["Theta (deg)", "Phi (deg)", "Frequency (MHz)"]);
            
            % Save the complete sorted measurement data, with the setup
            % (spacing, offset, port map, ...) in the file header.
            fullFilename = saveData(sortedResults, '', ...
                buildMeasurementHeader(app, PortMap.legacyTwoPort()));

            if ~isempty(fullFilename)
                loadData(app, 'Antenna', fullFilename);
                
                % Update dropdown values to match the new data.
                updateAntennaPlotDropdowns(app);

                % Plot for regular antenna data.
                plotAntenna2DRadiationPattern(app);
            end
        end

        % Close the progress dialog.
        close(d);

        % Return the VNA windows to continuous mode.
        vna.setContinuous(true);
    catch ME
        app.displayError(ME);
    end
end