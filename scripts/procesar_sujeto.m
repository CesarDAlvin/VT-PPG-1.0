function resumen = procesar_sujeto(id, archivosCSV, archivosTXT, carpeta, signos, excluir)
% PROCESAR_SUJETO  Dos registros del mismo voluntario. Signal Processing Toolbox.
% Sin argumentos abre un selector por registro. Con argumentos:
% S = procesar_sujeto("SUJ01", ["reg1.csv","reg2.csv"], ...
%         ["reg1.txt","reg2.txt"], "resultados_matlab", [1 -1; 1 -1]);
% signos: filas REG1 y REG2, columnas [BIO MAX]. Elegir tras ver el frente
% sistólico en el ECG y las PPG. En SUJ1Y: [1 -1; 1 -1].
% excluir (opcional): {numeros_de_latido_REG1,numeros_de_latido_REG2}.
% El ID determina la subcarpeta. Repetir el análisis allí actualiza sus tablas.
if nargin == 0
    id = input('ID del voluntario (sin nombres): ','s');
    archivosCSV = strings(2,1);
    archivosTXT = strings(2,1);
    for k = 1:2
        [f,d] = uigetfile('*.csv',sprintf('REG%d - MAX30102',k));
        assert(~isequal(f,0),'Falta seleccionar el CSV.');
        archivosCSV(k) = fullfile(d,f);
        [~,base] = fileparts(f);
        candidato = fullfile(d,[base '.txt']);
        if ~isfile(candidato)
            [g,d2] = uigetfile('*.txt',sprintf('REG%d - BIOPAC del mismo registro',k));
            assert(~isequal(g,0),'Falta seleccionar el TXT.');
            candidato = fullfile(d2,g);
        end
        archivosTXT(k) = candidato;
    end
    carpeta = fullfile(pwd,'resultados_matlab');
    signos = input('Signos [BIO MAX] por registro, por ejemplo [1 -1; 1 -1]: ');
    excluir = {[],[]};
elseif nargin < 5
    error('Indica ID, dos CSV, dos TXT, carpeta de salida y matriz de signos.');
elseif nargin < 6
    excluir = {[],[]};
end
id = string(id);
assert(isscalar(id) && ~isempty(regexp(char(id),'^[a-zA-Z0-9_-]+$','once')), ...
    'Usa un ID con letras, números, guion o guion bajo.');
archivosCSV = string(archivosCSV); archivosTXT = string(archivosTXT);
assert(numel(archivosCSV)==2 && numel(archivosTXT)==2, 'Se necesitan dos pares.');
assert(archivosCSV(1)~=archivosCSV(2) && archivosTXT(1)~=archivosTXT(2), ...
    'Los dos registros requieren archivos distintos.');
assert(isequal(size(signos),[2 2]) && all(ismember(signos(:),[-1 1])), ...
    'Los signos deben ser +1 o -1 en una matriz de 2 por 2.');
assert(iscell(excluir) && numel(excluir)==2,'Indica exclusiones para cada registro.');
destino = fullfile(carpeta,id);
salidas = cell(2,1);
for k = 1:2
    salidas{k} = registro(id,k,archivosCSV(k),archivosTXT(k),signos(k,:),excluir{k});
end
if ~isfolder(destino), mkdir(destino); end
filas = cell(2,1);
for k = 1:2
    v = salidas{k}; prefijo = fullfile(destino,"REG"+k+"_");
    writetable(v.ventanas,prefijo+"ventanas.csv");
    writetable(v.latidos,prefijo+"latidos.csv");
    exportgraphics(v.figMarcas,prefijo+"senales.png","Resolution",180);
    exportgraphics(v.figMedidas,prefijo+"calidad_y_resultados.png","Resolution",180);
    filas{k} = v.resumen;
end
resumen = vertcat(filas{:});
writetable(resumen,fullfile(destino,"resumen.csv"));
disp(resumen); fprintf('Resultados de %s en %s\n',id,destino);
end

function v = registro(id,k,csv,txt,signos,excluir)
fs = 1000; n = fs*120; t = (0:n-1)'/fs;
% El CSV trae microsegundos y cuentas; el TXT trae segundos y mV.
M = readtable(csv,'VariableNamingRule','preserve','CommentStyle','#');
nombres = ["Tiempo_us","Trigger","PPG_IR_MAX30102","PPG_RED_MAX30102"];
assert(all(ismember(nombres,string(M.Properties.VariableNames))),'Revisa la cabecera del CSV.');
maxDatos = M{:,cellstr(nombres)};
assert(isnumeric(maxDatos) && all(isfinite(maxDatos(:))),'CSV no numérico o incompleto.');
assert(all(diff(M.Tiempo_us)>0),'Marcas del MAX repetidas o fuera de orden.');
assert(all(ismember(M.Trigger,[0 1])),'Trigger del MAX distinto de 0/1.');
[iM,jM] = pulso(M.Trigger>0,true);
tm = (M.Tiempo_us(iM:jM)-M.Tiempo_us(iM))*1e-6; % incluye el punto de cierre
ir = M.PPG_IR_MAX30102(iM:jM);
assert(all(ir>=0 & ir<=2^18-1),'Cuentas IR incompatibles con 18 bits.');
dUs = diff(tm)*1e6;
if any(dUs < 1500 | dUs > 3500)
    warning('REG%d: intervalo nativo fuera de la tolerancia del firmware. Revisa el CSV.',k);
end
% Detectar el comienzo de las cuatro columnas numéricas en la exportación.
fid = fopen(txt,'rt'); assert(fid~=-1,'No se pudo abrir el TXT.');
limpiar = onCleanup(@()fclose(fid));
lineas = 0; linea = fgetl(fid);
while ischar(linea) && numel(sscanf(linea,'%f'))~=4
    lineas = lineas+1; linea = fgetl(fid);
end
assert(ischar(linea),'No se encontró la tabla del BIOPAC.');
clear limpiar
B = readmatrix(txt,'FileType','text','Delimiter',char(9),'NumHeaderLines',lineas);
assert(size(B,2)>=4 && all(isfinite(B(:,1:4)),'all'),'Revisa las filas del BIOPAC.');
tb = B(:,1); assert(all(abs(diff(tb)-1/fs)<1e-5),'El BIOPAC no está a 1000 Hz o presenta saltos.');
tr = B(:,4); [iB,jB] = pulso(tr>(max(tr)+min(tr))/2,false);
durB = tb(jB)-tb(iB); durM = tm(end);
assert(jB-iB>=n && durM>=120,'Se requieren 120 s completos dentro de ambos triggers.');
idx = iB+(0:n-1); ecg = B(idx,2); bio = B(idx,3);
% El segundo extra es un margen de adquisición. No se estiran los relojes.
% Los 120 000 puntos abarcan 0 a 119.999 s; no se extrapola en los extremos.
x = interp1(tm,ir,t,'spline'); nativas = ir(tm<120);
assert(all(isfinite(x)),'La rejilla común sale del intervalo nativo.');
escala = 2^18-1; enRango = nativas>=.4*escala & nativas<=.75*escala;

% Welch ANTES del pasabanda: ventana Hann de 4 s, 50 % de traslape.
canales = [ecg,bio,x]; bandas = [.5 35 40 100; .5 12 15 35; .5 12 15 35];
[P,f] = pwelch(detrend(canales),hann(4000),2000,4000,fs);
snr = zeros(1,3);
for c = 1:3
    util = bandpower(P(:,c),f,bandas(c,1:2),'psd');
    ruido = bandpower(P(:,c),f,bandas(c,3:4),'psd');
    snr(c) = 10*log10(util/ruido);
end
calidad = all(snr(2:3)>=12);
if ~calidad, warning('REG%d: SNR óptica <12 dB; la guía pide repetir. Resultados diagnósticos.',k); end

% butter(2,...,'bandpass') genera un pasabanda total de orden 4 por pasada.
[z,p,g] = butter(2,[.5 15]/(fs/2),'bandpass');
[sos,ganancia] = zp2sos(z,p,g);
ob = signos(1)*filtfilt(sos,ganancia,bio);
om = signos(2)*filtfilt(sos,ganancia,x);
db = gradient(ob)*fs; dm = gradient(om)*fs;
% Normalizar por ventana hace comparables mV/s y cuentas/s.
% La llamada no restringe el signo ni busca un máximo del valor absoluto.
tau = zeros(12,1); rho = tau; lag = tau;
for w = 1:12
    widx = (w-1)*10000+(1:10000);
    dmw = dm(widx); dbw = db(widx);
    assert(std(dmw)>0 && std(dbw)>0,'Ventana sin variación.');
    [corr,lags] = xcorr(zscore(dmw),zscore(dbw),'normalized');
    [rho(w),imax] = max(corr); lag(w) = lags(imax); tau(w) = lag(w)*1000/fs;
end
v.ventanas = table((1:12)',(0:11)'*10,(1:12)'*10,lag,tau,rho, ...
    'VariableNames',{'Ventana','Inicio_s','Fin_exclusivo_s','Lag_muestras','Tau_ms','Rho_max'});

% Localizar la actividad rápida del QRS y afinar la marca al máximo R local.
% Esto evita confundir una onda T positiva grande con un nuevo latido.
d = gradient(ecg);
energia = conv(d.^2,ones(65,1)/65,'same');
umbral = .25*(prctile(energia,99)-median(energia));
assert(umbral>0,'ECG sin energía QRS detectable.');
[~,q] = findpeaks(energia,'MinPeakDistance',300,'MinPeakProminence',umbral);
r = zeros(numel(q),1);
for j = 1:numel(q)
    a = max(1,q(j)-60); b = min(n,q(j)+60);
    [~,imax] = max(ecg(a:b)); r(j) = a+imax-1;
end
assert(numel(r)>=2 && all(diff(r)>0),'Revisa ECG y detección de R.');
assert(all(ismember(excluir,1:numel(r))),'La lista de exclusiones contiene un latido inexistente.');
% El pie operativo es el máximo de la pendiente sistólica.
% La ventana de 50 a 500 ms sigue el criterio de Calculos.m para estos adultos.
bPie = nan(size(r)); mPie = bPie; motivo = repmat("incluido",numel(r),1);
for j = 1:numel(r)
    a = r(j)+50; b = min(n,r(j)+500);
    if j<numel(r), b = min(b,r(j+1)-1); end
    if b < r(j)+500
        motivo(j) = "ventana incompleta"; continue
    end
    [~,pb] = max(db(a:b)); [~,pm] = max(dm(a:b));
    if any([pb pm]==1) || any([pb pm]==b-a+1)
        motivo(j) = "maximo en un limite"; continue
    end
    bPie(j) = a+pb-1; mPie(j) = a+pm-1;
end
motivo(excluir) = "revision manual";
ok = motivo=="incluido";
assert(nnz(ok)>=2,'Se necesitan al menos dos pares para calcular una DE.');
bPie(~ok) = NaN; mPie(~ok) = NaN;
tauMedia = mean(tau); patB = (bPie-r)*1000/fs; patM = (mPie-r)*1000/fs;
patC = patM-tauMedia; error0 = patM-patB; errorC = patC-patB;
v.latidos = table((1:numel(r))',t(r),(bPie-1)/fs,(mPie-1)/fs,ok,motivo, ...
    patB,patM,patC,error0,errorC,'VariableNames', ...
    {'Latido','R_s','Pie_BIO_s','Pie_MAX_s','Incluir','Motivo','PAT_BIO_ms', ...
    'PAT_MAX_crudo_ms','PAT_MAX_comp_ms','Error_crudo_ms','Error_comp_ms'});
[~,cName,cExt] = fileparts(csv); [~,bName,bExt] = fileparts(txt);
v.resumen = table(id,"REG"+k,cName+cExt,bName+bExt,tb(iB),tb(jB),durB,durM, ...
    1000*(durB-durM),numel(nativas),(numel(tm)-1)/durM,min(nativas),max(nativas), ...
    min(nativas)/escala*100,max(nativas)/escala*100,mean(nativas),100*mean(enRango), ...
    snr(1),snr(2),snr(3),calidad,signos(1),signos(2),12,tauMedia,std(tau),numel(r),nnz(ok),nnz(~ok), ...
    'VariableNames',{'Sujeto','Registro','CSV_original','TXT_original','Subida_BIO_s','Bajada_BIO_s', ...
    'Trigger_BIO_s','Trigger_MAX_s','Diferencia_duraciones_ms','Filas_MAX_120s','Fs_MAX_efectiva_Hz', ...
    'IR_min_cuentas','IR_max_cuentas','IR_min_pct','IR_max_pct','IR_media_cuentas','IR_en_banda_pct', ...
    'SNR_ECG_dB','SNR_BIO_dB','SNR_MAX_dB','Pasa_SNR_PPG','Signo_BIO','Signo_MAX', ...
    'N_ventanas','Tau_media_ms','Jitter_ms','R_detectadas','Latidos_usados','Latidos_excluidos'});
medidas = [patB,patM,patC,error0,errorC];
etiquetas = ["PAT_BIO","PAT_MAX_crudo","PAT_MAX_comp","Error_crudo","Error_comp"];
for j = 1:5
    v.resumen.(etiquetas(j)+"_media_ms") = mean(medidas(ok,j));
    v.resumen.(etiquetas(j)+"_DE_ms") = std(medidas(ok,j));
end

v.figMarcas = figure('Name',char(id+" REG"+k+" | Revisión de marcas"));
tl = tiledlayout(4,1); ax = gobjects(4,1);
ax(1)=nexttile; plot(t,ecg); hold on; plot(t(r),ecg(r),'ro'); ylabel('ECG (mV)');
ax(2)=nexttile; plot(t,ob); hold on; plot(t(bPie(ok)),ob(bPie(ok)),'ko'); ylabel('BIO (mV)');
ax(3)=nexttile; plot(t,om); hold on; plot(t(mPie(ok)),om(mPie(ok)),'ko'); ylabel('MAX (cuentas)');
ax(4)=nexttile; plot(t,zscore(db),t,zscore(dm)); ylabel('Pendiente (z)'); legend('BIO','MAX');
xlabel('Tiempo desde trigger (s)'); linkaxes(ax,'x'); xlim(ax(1),[0 5]);
title(tl,id+" · REG"+k+" · ampliar o desplazar para revisar los 120 s");
v.figMedidas = figure('Name',char(id+" REG"+k+" | Resultados"));
tl = tiledlayout(2,2);
nexttile; plot(f,10*log10(max(P,realmin))); xlim([0 105]); xline(60,':');
xlabel('Frecuencia (Hz)'); ylabel('PSD (dB re unidad²/Hz)'); legend('ECG','BIO','MAX'); grid on
nexttile; plot(1:12,tau,'o-'); yline(tauMedia,'--'); xlabel('Ventana de 10 s'); ylabel('Desfase (ms)'); grid on
nexttile; plot(t(r(ok)),medidas(ok,1:3),'.'); ylabel('PAT (ms)'); xlabel('Tiempo (s)'); legend('BIO','MAX crudo','MAX comp.'); grid on
nexttile; plot(t(r(ok)),[error0(ok),errorC(ok)],'.'); yline(0,':'); ylabel('Error MAX - BIO (ms)'); xlabel('Tiempo (s)'); legend('Crudo','Comp.'); grid on
title(tl,id+" · REG"+k);
end

function [i,j] = pulso(alto,permiteInicioAlto)
% En el CSV la primera muestra ya puede ser alta; el TXT debe mostrar la subida.
alto = logical(alto(:));
assert(~alto(end) && (permiteInicioAlto || ~alto(1)),'Trigger incompleto.');
i = find(diff([false;alto])==1); j = find(diff(alto)==-1)+1;
assert(isscalar(i) && isscalar(j) && j>i,'Se esperaba un solo pulso completo.');
end
