
#!/bin/bash

openvpn_config_path=/etc/openvpn
openvpn_server_addr=172.31.65.1
openvpn_server_hostname=vpn.server.com
openvpn_server_proto=udp
openvpn_server_port=1194


configs_store_path=./configs
server_config_name="server"
clients_config_names=( "developer" "browser" "phone" "build-server" )

openssl=/usr/bin/openssl
openvpn=/sbin/openvpn

echo "(C) Copyright Evgeny Sobolev (09.02.1984 y.b., Voronezh, RU)"
echo "Generating OpenVPN certificates"


echo "Save previous configuration"
rm -Rf ${configs_store_path}.old
mv ${configs_store_path} ${configs_store_path}.old
echo "Create confguration folder"
mkdir -p ${configs_store_path}
rm -Rf ${configs_store_path}/*


# ********** CERTIFICATES CONFIGURATRION ******************

echo "Start to configure certificates" 

server_path=${configs_store_path}/${server_config_name}
server_keys_path=${server_path}/keys

echo "Store server certificates to: ${server_path}"

ca_openssl_config=${server_keys_path}/ca.cnf
srv_openssl_config=${server_keys_path}/server.cnf


if [ -d ${server_path} ]; then
 rm  ${server_path}/*
else
 mkdir ${server_path} 
fi

if [ -d ${server_keys_path} ]; then
 rm  ${server_keys_path}/*
else
 mkdir ${server_keys_path} 
fi

echo "*********************************"
echo "Generating CA and Server certs   "
echo "*********************************"

cat >${ca_openssl_config}<<EOF
[ req ]
default_bits = 8192 
default_md = sha256
prompt = no
encrypt_key = no
distinguished_name = dn
x509_extensions = v3_ca
[ dn ]
C = RU
O = ${openvpn_server_hostname} 
CN = ca
[ v3_ca ]
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid:always,issuer
basicConstraints = critical, CA:true
keyUsage = critical, digitalSignature, cRLSign, keyCertSign
EOF

cat >${srv_openssl_config}<<EOF
[ req ]
default_bits = 8192 
default_md = sha256
prompt = no
encrypt_key = no
distinguished_name = dn
[ dn ]
C = RU
O = ${openvpn_server_hostname} 
CN = server 
[ v3_server ]
basicConstraints = CA:FALSE
nsCertType = server
nsComment = "OpenVPN Server Certificate"
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer:always
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth
EOF

echo "Generaing CA private key"
${openssl} genrsa -out ./${server_keys_path}/ca.key 8192 

echo "Generating self-signed CA cert"
${openssl} req -x509 -config ${ca_openssl_config} -sha256 -new ${PARAMS} -nodes -key ./${server_keys_path}/ca.key -days 3650 -out ./${server_keys_path}/ca.crt

echo "Generating server key and cert"
${openssl} req -new -config ${srv_openssl_config} -newkey rsa:8192 -nodes -keyout ./${server_keys_path}/server.key -out ./${server_keys_path}/server.csr

echo "Signing server certificate"
${openssl} x509 -req -days 360 -in ./${server_keys_path}/server.csr -CA ./${server_keys_path}/ca.crt -CAkey ./${server_keys_path}/ca.key -CAcreateserial -extfile ${srv_openssl_config} -extensions v3_server -out ./${server_keys_path}/server.crt

chmod 600 "${server_keys_path}/server.key"

#************************ Generating DH & TA keys ********************************
echo "Generating DH"
${openssl} dhparam -out ./${server_keys_path}/dh2048.pem 2048

echo "Generating ta.key"
${openvpn} --genkey secret ./${server_keys_path}/ta.key

echo "Generating tls-crypt-v2 server key"
${openvpn} --genkey tls-crypt-v2-server "${server_keys_path}/tls-crypt-v2-server.key"
chmod 600 "${server_keys_path}/tls-crypt-v2-server.key"

echo "Removing openssl ca config"
rm ${ca_openssl_config}

echo "Removing openssl server config"
rm ${srv_openssl_config}

echo "Removing server signing request"
rm ${server_keys_path}/server.csr

echo "Generating OpenVPN Server config"
cat >${server_path}/server.conf<<EOF
proto ${openvpn_server_proto} 
port ${openvpn_server_port} 
dev tun0
ca ${openvpn_config_path}/keys/ca.crt
cert ${openvpn_config_path}/keys/server.crt
key ${openvpn_config_path}/keys/server.key
dh ${openvpn_config_path}/keys/dh2048.pem
; tls-auth ${openvpn_config_path}/keys/ta.key 0
tls-crypt ${openvpn_config_path}/keys/ta.key
; tls-crypt-v2 ${openvpn_config_path}/keys/tls-crypt-v2-server.key
remote-cert-tls client
cipher AES-256-GCM
topology subnet
server 172.31.217.64 255.255.255.224
push "redirect-gateway def1 bypass-dhcp"
push "dhcp-option DNS 8.8.8.8"
push "dhcp-option DNS 8.8.4.4"
keepalive 5 35
comp-lzo yes
tun-mtu 1400
persist-key
persist-tun
status openvpn-status.log
verb 0
daemon
EOF



#************************ Generating clients configs & keys  ********************************
echo "*********************************"
echo "Generating clients configurations"
echo "*********************************"

for client in "${clients_config_names[@]}"; do 


echo "*********************************"
echo "Generating ${client} configuration"
echo "*********************************"


client_path=${configs_store_path}/${client}
client_keys_path=${client_path}/keys
client_cert_conf=${client_keys_path}/${client}_cert.conf
client_key=${client_keys_path}/${client}.key
client_crt=${client_keys_path}/${client}.crt
client_csr=${client_keys_path}/${client}.csr
client_ca=${client_keys_path}/ca.crt
client_tls_crypt_key=${client_keys_path}/${client}_tls_crypt_v2.key
client_config=${client_path}/${client}.conf
client_p12=${client_keys_path}/${client}.p12
client_pass_file=${client_keys_path}/${client}.pass


mkdir -p ${client_path}
mkdir -p ${client_keys_path}
rm ${client_path}/*
rm ${client_keys_path}/*

cat >${client_cert_conf}<<EOF
[ req ]
default_bits = 8192 
default_md = sha256
prompt = no
encrypt_key = no
distinguished_name = dn
[ dn ]
C = RU
O = ${openvpn_server_hostname} 
CN = ${client} 
[ v3_client ]
basicConstraints = CA:FALSE
nsCertType = client
nsComment = "OpenVPN Client Certificate"
subjectKeyIdentifier = hash
authorityKeyIdentifier = keyid,issuer:always
keyUsage = critical, digitalSignature
extendedKeyUsage = clientAuth
EOF

echo "Generating client key and cert"
${openssl} req -new -config ${client_cert_conf} -newkey rsa:8192 -nodes -keyout ${client_key} -out ${client_csr}
chmod 600 "${client_key}"

echo "Signing ${client} certificate"
${openssl} x509 -req -days 360 -in ${client_csr} -CA ${server_keys_path}/ca.crt -CAkey ${server_keys_path}/ca.key -CAcreateserial -extfile ${client_cert_conf} -extensions v3_client -out ./${client_crt}

echo "Copy CA into client config"
cp ${server_keys_path}/ca.crt ${client_keys_path}/ca.crt

echo "Copy ta into client config"
cp ${server_keys_path}/ta.key ${client_keys_path}/ta.key
chmod 600 "${client_keys_path}/ta.key"

echo "Generating tls-crypt-v2 client key for ${client}"
${openvpn} --tls-crypt-v2 "${server_keys_path}/tls-crypt-v2-server.key" \
  --genkey tls-crypt-v2-client "${client_tls_crypt_key}"
chmod 600 "${client_tls_crypt_key}"

echo "Generating password and PKCS12 for ${client}"
${openssl} rand -base64 18 | tr -d '/+=' > "${client_pass_file}"
chmod 600 "${client_pass_file}"

# Упаковываем ключ, сертификат клиента и сертификат CA в .p12
${openssl} pkcs12 -export \
  -inkey "${client_key}" \
  -in "${client_crt}" \
  -certfile "${server_keys_path}/ca.crt" \
  -name "${client}" \
  -passout file:"${client_pass_file}" \
  -out "${client_p12}"

chmod 600 "${client_p12}"

echo "Generating OpenVPN ${client} config"
cat >${client_config}<<EOF
client
proto ${openvpn_server_proto} 
dev tun0
remote ${openvpn_server_addr} ${openvpn_server_port}
resolv-retry infinite
nobind
persist-key
persist-tun
ca ${openvpn_config_path}/keys/ca.crt
cert ${openvpn_config_path}/keys/${client}.crt
key ${openvpn_config_path}/keys/${client}.key
; tls-auth ${openvpn_config_path}/keys/ta.key 1
tls-crypt ${openvpn_config_path}/keys/ta.key
;tls-crypt-v2 ${openvpn_config_path}/keys/${client}_tls_crypt_v2.key
remote-cert-tls server
cipher AES-256-GCM
comp-lzo yes
tun-mtu 1400
verb 3
keepalive 5 35
daemon
EOF

echo "Removing openssl config"
rm ${client_cert_conf}
rm ${client_csr}

done

chmod 600 "${server_keys_path}/ta.key"

echo "Removing CA key"
rm ${server_keys_path}/ca.key
rm ${server_keys_path}/ca.srl

echo "Keys are generated"



