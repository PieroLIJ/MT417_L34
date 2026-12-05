function [bits, st] = format_flush(st)
% FORMAT_FLUSH  Emite las tramas que quedaron pendientes al terminar, rellenando con ceros.
bits = zeros(0, 1);
for k = 1:numel(st.bs.slot)
    n    = min(numel(st.bs.main), st.bs.slot(k));
    bits = [bits; st.bs.hdr{k}; st.bs.main(1:n); zeros(st.bs.slot(k) - n, 1)];   %#ok<AGROW>
    st.bs.main = st.bs.main(n+1 : end);
end
st.bs.hdr = {};   st.bs.slot = [];
end
