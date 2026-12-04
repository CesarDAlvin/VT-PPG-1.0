function [porDisposicion, cambioPareado, sensibilidad] = resumen_grupal(archivo)
% Estadísticos del artículo a partir de la salida consolidada de procesar_sujeto.
% [posiciones, cambios, influencia] = resumen_grupal();
% La DE (std con peso 0) usa el divisor n-1. Las unidades son milisegundos.
if nargin == 0
    archivo = fullfile(fileparts(mfilename('fullpath')), '..', 'datos', 'resumen_grupal.csv');
end
T = readtable(archivo, 'TextType', 'string');
magnitudes = ["Tau_media_ms","Jitter_ms","PAT_BIO_media_ms", ...
    "PAT_MAX_crudo_media_ms","PAT_MAX_comp_media_ms", ...
    "Error_crudo_media_ms","Error_comp_media_ms"];
assert(all(ismember(["Sujeto","Registro",magnitudes], string(T.Properties.VariableNames))), ...
    'El archivo no contiene las columnas del resumen individual.');
r1 = sortrows(T(T.Registro == "REG1",:), 'Sujeto');
r2 = sortrows(T(T.Registro == "REG2",:), 'Sujeto');
assert(height(T) == 12 && height(r1) == 6 && isequal(r1.Sujeto,r2.Sujeto) ...
    && numel(unique(r1.Sujeto)) == 6 && any(r1.Sujeto == "SUJ6Y"), ...
    'Se necesita un REG1 y un REG2 por cada uno de los seis participantes.');
assert(all(isfinite(T{:,magnitudes}), 'all'), 'Hay medidas faltantes o no finitas.');

porDisposicion = table();
cambioPareado = table();
for incluirSujeto6 = [true false]
    conservar = (r1.Sujeto ~= "SUJ6Y") | incluirSujeto6;
    n = nnz(conservar);
    x1 = r1{conservar,magnitudes};
    x2 = r2{conservar,magnitudes};
    for j = 1:numel(magnitudes)
        col1 = x1(:,j); col2 = x2(:,j);
        bloque = table(n,magnitudes(j),mean(col1),std(col1),mean(col2),std(col2), ...
            'VariableNames',{'N_sujetos','Magnitud','Media_REG1','DE_REG1','Media_REG2','DE_REG2'});
        porDisposicion = [porDisposicion; bloque]; %#ok<AGROW>
        diferencia = col2 - col1;  % Mismo sujeto en las dos filas de lectura.
        cambio = table(n,magnitudes(j),mean(diferencia),std(diferencia), ...
            'VariableNames',{'N_sujetos','Magnitud','Media_REG2_menos_REG1','DE_del_cambio'});
        cambioPareado = [cambioPareado; cambio]; %#ok<AGROW>
    end
end

% La comparación de 11 tomas conserva REG1 de SUJ6Y. Cada toma pesa igual.
sensibilidad = table();
for omitirRegistro = [false true]
    mantener = ~(omitirRegistro & T.Sujeto == "SUJ6Y" & T.Registro == "REG2");
    A = T(mantener,:);
    tau = A.Tau_media_ms;
    crudo = A.Error_crudo_media_ms;
    comp = A.Error_comp_media_ms;
    valores = table(height(A),mean(tau),std(tau),mean(crudo),std(crudo), ...
        mean(comp),std(comp),mean(abs(crudo)),mean(abs(comp)), ...
        'VariableNames',{'N_tomas','Media_tau','DE_tau','Media_error_crudo','DE_error_crudo', ...
        'Media_error_comp','DE_error_comp','Media_abs_sesgo_crudo','Media_abs_sesgo_comp'});
    sensibilidad = [sensibilidad; valores]; %#ok<AGROW>
end
end
