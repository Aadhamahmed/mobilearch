// import 'package:flutter/material.dart';
// import 'package:newmsdcarcheive/sqldb.dart';
//
// class TestDatabase extends StatefulWidget{
//   const TestDatabase({Key? key}) : super(key: key);
//   @override
//   State<TestDatabase> createState() => _TestDatabase();
// }
//
// class _TestDatabase extends State<TestDatabase>{
//   SqlDb sqlDb = SqlDb();
//
//   Future<List<Map>> showdata() async {
//     List<Map> response = await sqlDb.readData("SELECT * FROM signature");
//     return response;
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     return Scaffold(
//       body: SingleChildScrollView(
//         child: Column(
//           children: [
//             Center(
//               child: MaterialButton(
//                 color: Colors.red,
//                 textColor: Colors.white,
//                 onPressed: ()async{
//                   int response = await sqlDb.insertData(
//                       "INSERT INTO 'signature' ('name', 'signature_path', 'color') VALUES ('second signature', 'some_path.png', '#000000')"
//                   );
//                   //                 },
//                 child: Text("Insert Data"),
//                 ),
//             ),
//             const SizedBox(height: 50,),
//             Center(
//               child: MaterialButton(
//                 color: Colors.red,
//                 textColor: Colors.white,
//                 onPressed: ()async{
//                   List<Map> response = await sqlDb.readData("SELECT * FROM 'signature'");
//                   //                 },
//                 child: Text("Read Data"),
//                 ),
//             ),
//             Center(
//               child: MaterialButton(
//                 color: Colors.red,
//                 textColor: Colors.white,
//                 onPressed: ()async{
//                   int response = await sqlDb.deleteData("DELETE FROM 'signature' WHERE id = 6 ");
//                   //                 },
//                 child: Text("Delete Data"),
//               ),
//             ),
//             Center(
//               child: MaterialButton(
//                 color: Colors.red,
//                 textColor: Colors.white,
//                 onPressed: ()async{
//                   int response = await sqlDb.updateData("UPDATE 'signature' SET 'name' = 'Mohamed' WHERE id = 1");
//                   //                 },
//                 child: Text("Update Data"),
//               ),
//             ),
//             FutureBuilder(future: showdata(),
//                 builder: (BuildContext context, AsyncSnapshot<List<Map>> snapshot) {
//                   if(snapshot.hasData){
//                     return ListView.builder(
//                       itemCount: snapshot.data!.length,
//                       physics: NeverScrollableScrollPhysics(),
//                       shrinkWrap: true,
//                       itemBuilder: (context, i) {
//                         return Card(child: ListTile(
//                           title: Text("${snapshot.data![i]['name']}"),
//                         ),);
//                     },);
//                   }
//                   return Center(child: CircularProgressIndicator(),);
//                 })
//           ],
//         ),
//       ),
//     );
//   }
//
// }