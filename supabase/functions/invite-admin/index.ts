import {createClient} from "https://esm.sh/@supabase/supabase-js@2.38.4";
const headers={"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"authorization,apikey,x-client-info,content-type","Content-Type":"application/json"};
Deno.serve(async req=>{
 if(req.method==="OPTIONS")return new Response("ok",{headers});
 try{
 const url=Deno.env.get("SUPABASE_URL")!;
 const caller=createClient(url,Deno.env.get("SUPABASE_ANON_KEY")!,{global:{headers:{Authorization:req.headers.get("Authorization")||""}}});
 const {email}=await req.json();
 const redirectTo=Deno.env.get("ADMIN_REDIRECT_URL");
 if(!redirectTo)throw Error();
 const {data:id,error}=await caller.rpc("create_admin_invitation",{address:email});
 if(error)return new Response(JSON.stringify({error:"Invitation denied"}),{status:403,headers});
 const server=createClient(url,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
 const invited=await server.auth.admin.inviteUserByEmail(email,{redirectTo});
 if(invited.error)throw invited.error;
 const saved=await server.from("admin_invitations").update({recipient:invited.data.user.id}).eq("id",id).select("id").single();
 if(saved.error)throw saved.error;
 return new Response(JSON.stringify({id}),{headers});
 }catch{return new Response(JSON.stringify({error:"Invitation delivery failed"}),{status:400,headers});}
});
